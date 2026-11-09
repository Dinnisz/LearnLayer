#!/usr/bin/env python3
"""Checks that the KV-cache decoder (decoder_model_merged.onnx) decodes greedily exactly as the pinned
decoder_model.onnx, and times both.

Rough script: four inputs (two random, two with a black bar), up to 200 tokens each, greedy. Step 1 feeds the
start token with empty past tensors and use_cache_branch off; later steps feed the last token, the decoder past
from the previous step and the encoder past from step 1 (later encoder presents are dummies).
use_cache_branch is fed as the model declares it (bool, or uint8 after export-mathocr-past.py --retype).

Usage:
    verify-mathocr-past.py SRC_DIR MERGED    # SRC_DIR: encoder_model.onnx, decoder_model.onnx, generation_config.json

Python deps: numpy onnxruntime.
"""
import json
import os
import sys
import time

import numpy as np
import onnxruntime as ort


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, merged = sys.argv[1], sys.argv[2]
    gc = json.load(open(os.path.join(src, "generation_config.json")))
    start, eos = gc.get("decoder_start_token_id", 2), gc.get("eos_token_id", 2)
    enc = ort.InferenceSession(os.path.join(src, "encoder_model.onnx"))
    old = ort.InferenceSession(os.path.join(src, "decoder_model.onnx"))
    mg = ort.InferenceSession(merged)
    inputs = {i.name: i for i in mg.get_inputs()}
    branch = np.uint8 if inputs["use_cache_branch"].type == "tensor(uint8)" else np.bool_
    onames = [o.name for o in mg.get_outputs()]
    same = True
    for seed in range(4):
        x = np.random.RandomState(seed).rand(1, 3, 384, 384).astype(np.float32) * 2 - 1
        if seed > 1:
            x[:] = 1.0
            x[:, :, 150:230, 60 + seed * 20:300] = -1.0
        h = enc.run(None, {"pixel_values": x})[0]

        ids = [start]
        t = time.time()
        for _ in range(200):
            logits = old.run(None, {"input_ids": np.array([ids]), "encoder_hidden_states": h})[0]
            n = int(logits[0, -1].argmax())
            ids.append(n)
            if n == eos:
                break
        t_old = time.time() - t

        past = {}
        for name, i in inputs.items():
            if name.startswith("past_key_values"):
                heads, head_dim = i.shape[1], i.shape[3]
                past[name] = np.zeros((1, heads, 0, head_dim), np.float32)
        ids2 = [start]
        t = time.time()
        first = True
        for _ in range(200):
            feed = {
                "input_ids": np.array([ids2]) if first else np.array([[ids2[-1]]]),
                "encoder_hidden_states": h,
                "use_cache_branch": np.array([not first], dtype=branch),
            }
            feed.update(past)
            outs = mg.run(None, feed)
            n = int(outs[0][0, -1].argmax())
            ids2.append(n)
            for name, value in zip(onames, outs):
                if name.startswith("present") and (first or ".decoder." in name):
                    past[name.replace("present", "past_key_values")] = value
            first = False
            if n == eos:
                break
        same &= ids == ids2
        print(seed, len(ids), ids == ids2, "old %.2fs past %.2fs" % (t_old, time.time() - t))
    sys.exit(0 if same else 1)


if __name__ == "__main__":
    main()
