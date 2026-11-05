The default spoken tutor is ElevenLabs `river` on OpenRouter: the models-API premade voice that is relaxed and gender-neutral, so the assistant stays calm, clear, and mid-pitch in pt-PT, en, es, fr, and de.

## Local formula reader (optional)

The Pix2Text formula model (~120 MB) is not in the repository. To read formulas on the Mac, fetch it once before building:

```sh
Tools/fetch-mathocr-model.sh
```

It downloads `encoder_model.onnx`, `decoder_model.onnx` and `tokenizer.json` from Hugging Face (`breezedeus/pix2text-mfr-1.5`, pinned revision) into `LearnLayer/Resources/MathOCR/`, checks each SHA-256, and skips files that are already there and correct. Run it again to repair a bad download. Without these files the app still builds, and questions are read in the cloud.
