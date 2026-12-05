import { describe, expect, it } from "vitest";
import { generationIdFromSSE, tapSSE } from "../src/proxy";
import { inputFloorMicros } from "../src/pricing";

function endlessUpstream(first: string): ReadableStream<Uint8Array> {
  let sent = false;
  return new ReadableStream<Uint8Array>({
    pull(controller) {
      if (!sent) {
        sent = true;
        controller.enqueue(new TextEncoder().encode(first));
      }
      // Then nothing more: the model is still writing when the client hangs up.
      return new Promise(() => undefined);
    },
  });
}

describe("tapSSE (ronda 2, A1)", () => {
  it("settles once, as cancelled, when the client cancels mid-stream, and finished resolves", async () => {
    const calls: Array<{ text: string; cancelled: boolean }> = [];
    const tapped = tapSSE(endlessUpstream('data: {"id":"gen-abc","choices":[]}\n\n'), async (text, cancelled) => {
      calls.push({ text, cancelled });
    });
    const reader = tapped.stream.getReader();
    const first = await reader.read();
    expect(new TextDecoder().decode(first.value)).toContain("gen-abc");
    await reader.cancel();
    await expect(tapped.finished).resolves.toContain("gen-abc");
    expect(calls).toEqual([{ text: 'data: {"id":"gen-abc","choices":[]}\n\n', cancelled: true }]);
  });

  it("settles once, not cancelled, when the stream is read to the end", async () => {
    const calls: boolean[] = [];
    const source = new Response("data: [DONE]\n\n").body!;
    const tapped = tapSSE(source, async (_text, cancelled) => {
      calls.push(cancelled);
    });
    await new Response(tapped.stream).text();
    await tapped.finished;
    expect(calls).toEqual([false]);
  });

  it("finds the generation id and prices the input floor", () => {
    expect(generationIdFromSSE('data: {"id":"gen-1764-xyz","object":"chat.completion.chunk"}')).toBe("gen-1764-xyz");
    expect(generationIdFromSSE('data: {"id":"chatcmpl-1"}')).toBeNull();
    // 300 000 bytes ≈ 100 000 tokens; Haiku input at 1 micro per token.
    expect(inputFloorMicros("anthropic/claude-haiku-5.5", 300_000)).toBe(100_000);
    expect(inputFloorMicros("anthropic/claude-sonnet-5.5", 300_000)).toBe(300_000);
    expect(inputFloorMicros("unknown/model", 3)).toBe(3);
  });
});
