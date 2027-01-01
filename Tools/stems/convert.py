#!/usr/bin/env python3
"""Converts Deezer's Spleeter 4-stem weights (MIT licence) to a Core ML package.

    python3.12 -m venv venv && venv/bin/pip install -r requirements.txt
    venv/bin/python convert.py

Steps: download (checksum pinned) -> rebuild the network in PyTorch -> load weights ->
verify against a TensorFlow rebuild of the reference graph -> convert -> 8-bit weights.
The result is written to App/Models/StemSeparator.mlpackage.
"""
import argparse, hashlib, os, pathlib, tarfile, urllib.request
import numpy as np

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "3")
URL = "https://github.com/deezer/spleeter/releases/download/v1.4.0/4stems.tar.gz"
SHA256 = "3adb4a50ad4eb18c7c4d65fcf4cf2367a07d48408a5eb7d03cd20067429dfaa8"
STEMS = ["vocals", "drums", "bass", "other"]
T, F = 512, 1024
HERE = pathlib.Path(__file__).resolve().parent


def fetch(work):
    work.mkdir(parents=True, exist_ok=True)
    archive = work / "4stems.tar.gz"
    if not archive.exists():
        urllib.request.urlretrieve(URL, archive)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    if digest != SHA256:
        raise SystemExit(f"checksum mismatch: {digest}")
    with tarfile.open(archive) as t:
        t.extractall(work / "weights", filter="data")
    return work / "weights" / "model"


def variables(path):
    import tensorflow as tf
    r = tf.train.load_checkpoint(str(path))
    return {k: r.get_tensor(k) for k in r.get_variable_to_shape_map() if "Adam" not in k}


def name(base, i):
    return base if i == 0 else f"{base}_{i}"


def torch_model(v):
    import torch
    from torch import nn
    import torch.nn.functional as fn

    class UNet(nn.Module):
        """One instrument. Mirrors spleeter/model/functions/unet.py with ELU activations."""

        def __init__(self, s):
            super().__init__()
            down = [2, 16, 32, 64, 128, 256, 512]
            self.down = nn.ModuleList(nn.Conv2d(down[i], down[i + 1], 5, 2) for i in range(6))
            self.bn = nn.ModuleList(nn.BatchNorm2d(down[i + 1], eps=1e-3) for i in range(5))
            ins, outs = [512, 512, 256, 128, 64, 32], [256, 128, 64, 32, 16, 1]
            self.up = nn.ModuleList(nn.ConvTranspose2d(ins[i], outs[i], 5, 2) for i in range(6))
            self.ubn = nn.ModuleList(nn.BatchNorm2d(outs[i], eps=1e-3) for i in range(6))
            self.last = nn.Conv2d(1, 2, 4, dilation=2, padding=3)
            put = lambda p, a: p.data.copy_(torch.from_numpy(np.ascontiguousarray(a)))

            def bn(m, i):
                n = name("batch_normalization", i)
                put(m.weight, v[n + "/gamma"]); put(m.bias, v[n + "/beta"])
                put(m.running_mean, v[n + "/moving_mean"]); put(m.running_var, v[n + "/moving_variance"])

            # Seven convolutions, six transposed ones and twelve norms per instrument.
            for i in range(7):
                m = self.down[i] if i < 6 else self.last
                n = name("conv2d", s * 7 + i)
                put(m.weight, v[n + "/kernel"].transpose(3, 2, 0, 1)); put(m.bias, v[n + "/bias"])
            for i in range(6):
                n = name("conv2d_transpose", s * 6 + i)
                put(self.up[i].weight, v[n + "/kernel"].transpose(3, 2, 0, 1)); put(self.up[i].bias, v[n + "/bias"])
                bn(self.ubn[i], s * 12 + 6 + i)
            for i in range(5):
                bn(self.bn[i], s * 12 + i)

        def forward(self, x):
            skips, h = [], x
            for i in range(6):
                c = self.down[i](fn.pad(h, (1, 2, 1, 2)))
                skips.append(c)
                if i < 5:
                    h = fn.elu(self.bn[i](c))
            h = skips[5]
            for i in range(6):
                u = self.up[i](h)[:, :, 1:-2, 1:-2]
                u = self.ubn[i](fn.elu(u))
                h = torch.cat([skips[4 - i], u], 1) if i < 5 else u
            return torch.sigmoid(self.last(h)) * x

    class All(nn.Module):
        def __init__(self):
            super().__init__()
            self.nets = nn.ModuleList(UNet(s) for s in range(4))

        def forward(self, magnitude):
            return tuple(n(magnitude) for n in self.nets)

    return All().eval()


def tf_reference(v, x):
    """Independent TensorFlow rebuild of the published graph, used only to check the port."""
    import tensorflow as tf
    out = []
    for s in range(4):
        def bn(h, i):
            n = name("batch_normalization", s * 12 + i)
            return tf.nn.batch_normalization(h, v[n + "/moving_mean"], v[n + "/moving_variance"], v[n + "/beta"], v[n + "/gamma"], 1e-3)
        h, skips = tf.constant(x), []
        for i in range(6):
            n = name("conv2d", s * 7 + i)
            c = tf.nn.conv2d(h, v[n + "/kernel"], 2, "SAME") + v[n + "/bias"]
            skips.append(c)
            h = tf.nn.elu(bn(c, i))
        h = skips[5]
        for i in range(6):
            n = name("conv2d_transpose", s * 6 + i)
            k = v[n + "/kernel"]
            shape = [h.shape[0], h.shape[1] * 2, h.shape[2] * 2, k.shape[2]]
            u = tf.nn.elu(tf.nn.conv2d_transpose(h, k, shape, 2, "SAME") + v[n + "/bias"])
            u = bn(u, 6 + i)
            h = tf.concat([skips[4 - i], u], -1) if i < 5 else u
        n = name("conv2d", s * 7 + 6)
        m = tf.nn.sigmoid(tf.nn.conv2d(h, v[n + "/kernel"], 1, "SAME", dilations=2) + v[n + "/bias"])
        out.append((m * x).numpy())
    return out


def snr(ref, x):
    return 10 * np.log10((ref ** 2).sum() / max(((ref - x) ** 2).sum(), 1e-20))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--work", type=pathlib.Path, default=HERE / "work")
    p.add_argument("--out", type=pathlib.Path, default=HERE.parents[1] / "App/Models/StemSeparator.mlpackage")
    a = p.parse_args()
    import torch
    v = variables(fetch(a.work))
    model = torch_model(v)
    x = np.abs(np.random.default_rng(0).normal(0, 20, (1, 2, T, F))).astype(np.float32) * np.exp(-np.arange(F) / 200).astype(np.float32)
    with torch.no_grad():
        ours = [o.numpy() for o in model(torch.from_numpy(x))]
    for s, o, r in zip(STEMS, ours, tf_reference(v, x.transpose(0, 2, 3, 1))):
        q = snr(r.transpose(0, 3, 1, 2), o)
        print(f"{s}: port vs TensorFlow reference {q:.1f} dB")
        assert q > 80, "port does not match the reference network"

    import coremltools as ct
    import coremltools.optimize.coreml as cto
    traced = torch.jit.trace(model, torch.from_numpy(x))
    # The vocal network subtracts large, nearly equal numbers, so half-precision arithmetic costs it about 12 dB
    # of accuracy. It is traced first: everything up to the first masking product belongs to it.
    def half(op):
        for o in op.enclosing_block.operations:
            if o is op:
                return False
            if o.op_type == "mul":
                return True
        return True

    ml = ct.convert(traced, convert_to="mlprogram", minimum_deployment_target=ct.target.iOS17,
                    inputs=[ct.TensorType("magnitude", (1, 2, T, F))],
                    outputs=[ct.TensorType(s) for s in STEMS], compute_precision=ct.transform.FP16ComputePrecision(op_selector=half))
    ml = cto.linear_quantize_weights(ml, cto.OptimizationConfig(
        global_config=cto.OpLinearQuantizerConfig(mode="linear_symmetric", granularity="per_channel", weight_threshold=2048)))
    ml.author = "Deezer Research (Spleeter), converted for Shooting Star"
    ml.license = "MIT"
    ml.short_description = "Four-stem source separation U-Nets operating on STFT magnitudes."
    ml.version = "spleeter-4stems-1.4.0"
    ml.save(str(a.out))
    print("wrote", a.out)


if __name__ == "__main__":
    main()
