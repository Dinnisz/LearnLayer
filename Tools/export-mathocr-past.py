#!/usr/bin/env python3
"""Exports the Pix2Text MFR 1.5 decoder with a KV cache (decoder_model_merged.onnx) from the pinned ONNX.

Rough script. The pinned repo ships only ONNX (encoder_model.onnx, decoder_model.onnx without past keys and
values), so it first rebuilds a PyTorch VisionEncoderDecoderModel from the ONNX initializers ("rebuild3"):
initializers whose names match the state dict are copied; each MatMul weight is transposed and named after the
bias of the Add that follows it; the 256x1868 MatMul with no bias is `decoder.output_projection`. The rebuilt
model is checked against the ONNX (max logit diff printed), saved, and exported with
`optimum-cli export onnx --task image-to-text-with-past`. Last, `use_cache_branch` is retyped from bool to uint8
(a Cast to bool in front of it): the ONNX Runtime Objective-C bindings the app uses have no bool tensors.

Usage:
    export-mathocr-past.py SRC_DIR OUT_DIR    # SRC_DIR: the pinned repo files (*.onnx, *config.json, tokenizer)
    export-mathocr-past.py --retype MERGED    # only the last step, in place, on an already exported file

Python deps: torch transformers optimum-onnx onnx onnxruntime. Check the result with verify-mathocr-past.py.
"""
import argparse
import os
import shutil
import subprocess
import sys

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper


def rebuild(src, out):
    import onnxruntime as ort
    import torch
    from transformers import VisionEncoderDecoderConfig, VisionEncoderDecoderModel

    cfg = VisionEncoderDecoderConfig.from_pretrained(src)
    model = VisionEncoderDecoderModel(cfg).eval()
    sd = model.state_dict()
    new = {}
    for name, prefix in [("encoder_model.onnx", "encoder."), ("decoder_model.onnx", "")]:
        m = onnx.load(os.path.join(src, name))
        init = {i.name: torch.from_numpy(numpy_helper.to_array(i).copy()) for i in m.graph.initializer}
        consumers = {}
        for n in m.graph.node:
            for x in n.input:
                consumers.setdefault(x, []).append(n)
        for k, v in init.items():
            if prefix + k in sd:
                new[prefix + k] = v
        for n in m.graph.node:
            if n.op_type != "MatMul":
                continue
            w = [x for x in n.input if x in init and prefix + x not in sd]
            if not w:
                continue
            bias = [x for c in consumers.get(n.output[0], []) if c.op_type == "Add"
                    for x in c.input if x.endswith(".bias") and prefix + x in sd]
            if bias:
                new[prefix + bias[0][:-5] + ".weight"] = init[w[0]].T.contiguous()
            elif init[w[0]].shape[-1] == cfg.decoder.vocab_size:
                new["decoder.output_projection.weight"] = init[w[0]].T.contiguous()
    print("missing", [k for k in sd if k not in new])
    model.load_state_dict(new, strict=False)

    enc = ort.InferenceSession(os.path.join(src, "encoder_model.onnx"))
    dec = ort.InferenceSession(os.path.join(src, "decoder_model.onnx"))
    x = np.random.RandomState(0).randn(1, 3, 384, 384).astype(np.float32)
    h = enc.run(None, {"pixel_values": x})[0]
    ids = np.array([[cfg.decoder_start_token_id or 2, 5, 9, 12]], dtype=np.int64)
    lo = dec.run(None, {"input_ids": ids, "encoder_hidden_states": h})[0]
    with torch.no_grad():
        ht = model.encoder(torch.from_numpy(x)).last_hidden_state
        lt = model.decoder(input_ids=torch.from_numpy(ids), encoder_hidden_states=ht).logits
    print("enc diff", np.abs(ht.numpy() - h).max(), "dec diff", np.abs(lt.numpy() - lo).max())

    model.save_pretrained(out)
    for f in ["tokenizer.json", "tokenizer_config.json", "special_tokens_map.json", "preprocessor_config.json", "generation_config.json"]:
        if os.path.exists(os.path.join(src, f)):
            shutil.copy(os.path.join(src, f), os.path.join(out, f))


def retype_use_cache_branch(path):
    """bool → uint8 graph input, cast back to bool for the nodes that read it. Exact: same weights, same outputs."""
    m = onnx.load(path)
    graph = m.graph
    inp = next((i for i in graph.input if i.name == "use_cache_branch"), None)
    if inp is None or inp.type.tensor_type.elem_type != TensorProto.BOOL:
        print("use_cache_branch is already not bool:", path)
        return
    inp.type.tensor_type.elem_type = TensorProto.UINT8
    cast = "use_cache_branch_bool"

    def rename(nodes):
        for n in nodes:
            for i, x in enumerate(n.input):
                if x == "use_cache_branch":
                    n.input[i] = cast
            for a in n.attribute:
                if a.type == onnx.AttributeProto.GRAPH:
                    rename(a.g.node)
                for g in a.graphs:
                    rename(g.node)

    rename(graph.node)
    graph.node.insert(0, helper.make_node("Cast", ["use_cache_branch"], [cast], to=TensorProto.BOOL, name="use_cache_branch_cast"))
    onnx.save(m, path)
    print("use_cache_branch: bool → uint8:", path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("src", nargs="?", help="the pinned pix2text-mfr-1.5 files")
    parser.add_argument("out", nargs="?", help="where the export goes (OUT/pt: PyTorch, OUT/past: ONNX with past)")
    parser.add_argument("--retype", metavar="MERGED", help="only retype use_cache_branch in this file")
    args = parser.parse_args()
    if args.retype:
        retype_use_cache_branch(args.retype)
        return
    if not args.src or not args.out:
        parser.error("SRC_DIR and OUT_DIR, or --retype MERGED")
    pt, past = os.path.join(args.out, "pt"), os.path.join(args.out, "past")
    rebuild(args.src, pt)
    subprocess.run(["optimum-cli", "export", "onnx", "--model", pt, "--task", "image-to-text-with-past", past], check=True)
    retype_use_cache_branch(os.path.join(past, "decoder_model_merged.onnx"))


if __name__ == "__main__":
    sys.exit(main())
