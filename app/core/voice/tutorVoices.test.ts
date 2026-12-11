import { describe, expect, it } from "vitest";
import { TutorVoicePlan, geminiSpeechModel, kokoroSpeechModel, tutorVoices, wavFromPCM } from "./tutorVoices";

describe("TutorVoicePlan", () => {
  it("starts Portuguese with Achernar and English with Leda", () => {
    expect(TutorVoicePlan.chosen("pt", null).voice).toBe("Achernar");
    expect(TutorVoicePlan.chosen("en", null).voice).toBe("Leda");
  });

  it("keeps a stored voice only for its own language", () => {
    expect(TutorVoicePlan.chosen("pt", "charon-pt").id).toBe("charon-pt");
    expect(TutorVoicePlan.chosen("en", "orus-us").id).toBe("orus-us");
    expect(TutorVoicePlan.chosen("pt", "orus-us").id).toBe("achernar-pt");
    expect(TutorVoicePlan.chosen("en", "nJ5NFqyKb8kn9JBPmo6i").id).toBe("leda-gb");
  });

  it("offers two Portuguese and four English voices", () => {
    expect(TutorVoicePlan.options("pt").map((voice) => voice.id)).toEqual(["achernar-pt", "charon-pt"]);
    expect(TutorVoicePlan.options("en").map((voice) => voice.id)).toEqual([
      "leda-gb",
      "charon-gb",
      "orus-us",
      "kokoro-us",
    ]);
  });

  it("asks Kokoro for MP3 without instructions and plays it as it comes", () => {
    const kokoro = TutorVoicePlan.chosen("en", "kokoro-us");
    expect(TutorVoicePlan.request(kokoro, "Let's go.")).toEqual({
      model: kokoroSpeechModel,
      input: "Let's go.",
      voice: "af_heart",
      response_format: "mp3",
    });
    expect(TutorVoicePlan.mime(kokoro)).toBe("audio/mpeg");
    expect(TutorVoicePlan.audio(kokoro, new Uint8Array([7, 8, 9]))).toEqual(new Uint8Array([7, 8, 9]));
    expect(TutorVoicePlan.audio(kokoro, new Uint8Array())).toBeNull();
    expect(TutorVoicePlan.mime(TutorVoicePlan.chosen("en", "leda-gb"))).toBe("audio/wav");
  });

  it("asks Gemini for raw PCM with the accent in the instructions", () => {
    const body = TutorVoicePlan.request(TutorVoicePlan.chosen("pt", "charon-pt"), "Vamos por partes.");
    expect(body).toEqual({
      model: geminiSpeechModel,
      input: "Vamos por partes.",
      voice: "Charon",
      instructions: expect.stringContaining("português europeu"),
      response_format: "pcm",
    });
    for (const voice of tutorVoices.filter((item) => item.language === "pt")) {
      expect(voice.instructions).toContain("nunca brasileiro");
    }
  });
});

describe("wavFromPCM", () => {
  it("puts a 24 kHz mono 16-bit header in front of the samples", () => {
    const wav = wavFromPCM(new Uint8Array([1, 2, 3, 4, 5]))!;
    const view = new DataView(wav.buffer);
    expect(String.fromCharCode(...wav.slice(0, 4))).toBe("RIFF");
    expect(String.fromCharCode(...wav.slice(8, 12))).toBe("WAVE");
    expect(view.getUint16(22, true)).toBe(1);
    expect(view.getUint32(24, true)).toBe(24_000);
    expect(view.getUint16(34, true)).toBe(16);
    // An odd trailing byte is dropped: half a sample can't be played.
    expect(view.getUint32(40, true)).toBe(4);
    expect(Array.from(wav.slice(44))).toEqual([1, 2, 3, 4]);
  });

  it("gives nothing for an empty answer", () => {
    expect(wavFromPCM(new Uint8Array())).toBeNull();
  });
});
