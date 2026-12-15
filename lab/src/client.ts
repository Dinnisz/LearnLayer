// An OpenAI-compatible chat call that times itself: OpenRouter, llama.cpp's `llama-server`, Ollama and LM Studio all
// speak it, so the same lab runs a paid model and a local one the same way. Streamed, so the time to the first word
// is measured (the mascot starts talking at the first beat).

export interface Target {
  /** How results name it ("omni-edu-4b-q4km-local"). */
  id: string;
  /** "openrouter" goes through openrouter.ai with the key in OPENROUTER_API_KEY; "local" to `baseUrl`, free. */
  kind: "openrouter" | "local";
  /** The model id the server knows it by. `$lessonModel` and `$strongModel` read the app's main. */
  model: string;
  baseUrl?: string;
  /** What it is, in a line: the base model, the tuning, the quantisation. */
  about: string;
  /** Sent as `response_format: json_schema` (all four servers support it). */
  jsonSchema?: boolean;
  /** Extra body fields (`reasoning`, `provider`, `chat_template_kwargs`…). */
  extra?: Record<string, unknown>;
  /** Hardware the local numbers were measured on, written by hand ("MacBook Air M3, 16 GB"). */
  hardware?: string;
}

export interface Call {
  system: string;
  user: string;
  schemaName: string;
  schema: unknown;
  maxTokens: number;
  temperature?: number;
}

export interface Timed {
  content: string;
  /** Seconds to the first token of content. */
  firstToken: number | null;
  seconds: number;
  promptTokens: number | null;
  completionTokens: number | null;
  /** USD, from OpenRouter's usage accounting; 0 for a local model. */
  cost: number;
  served: string | null;
  finishReason: string | null;
}

const openRouterBase = "https://openrouter.ai/api/v1";

export async function complete(target: Target, call: Call): Promise<Timed> {
  const base = target.kind === "openrouter" ? openRouterBase : (target.baseUrl ?? "http://127.0.0.1:8080/v1");
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (target.kind === "openrouter") {
    headers["Authorization"] = `Bearer ${process.env.OPENROUTER_API_KEY ?? "sk-or-placeholder"}`;
    headers["X-Title"] = "LearnLayer lab";
  }
  const body: Record<string, unknown> = {
    model: target.model,
    messages: [
      { role: "system", content: call.system },
      { role: "user", content: call.user },
    ],
    max_tokens: call.maxTokens,
    temperature: call.temperature ?? 0.3,
    stream: true,
    stream_options: { include_usage: true },
    ...(target.kind === "openrouter" ? { usage: { include: true } } : {}),
    ...(target.extra ?? {}),
  };
  body["response_format"] =
    target.jsonSchema === false
      ? { type: "json_object" }
      : { type: "json_schema", json_schema: { name: call.schemaName, strict: true, schema: call.schema } };

  const started = performance.now();
  const response = await fetch(`${base}/chat/completions`, { method: "POST", headers, body: JSON.stringify(body) });
  if (!response.ok || !response.body) {
    throw new Error(`${target.id}: HTTP ${response.status} ${(await response.text()).slice(0, 400)}`);
  }
  let content = "";
  let firstToken: number | null = null;
  let usage: Record<string, unknown> | null = null;
  let served: string | null = null;
  let finishReason: string | null = null;
  const decoder = new TextDecoder();
  let buffer = "";
  for await (const chunk of response.body as unknown as AsyncIterable<Uint8Array>) {
    buffer += decoder.decode(chunk, { stream: true });
    let newline: number;
    while ((newline = buffer.indexOf("\n")) >= 0) {
      const line = buffer.slice(0, newline).trim();
      buffer = buffer.slice(newline + 1);
      if (!line.startsWith("data:")) continue;
      const data = line.slice(5).trim();
      if (data === "[DONE]") continue;
      let event: Record<string, unknown>;
      try {
        event = JSON.parse(data) as Record<string, unknown>;
      } catch {
        continue;
      }
      if (typeof event["model"] === "string") served = event["model"];
      if (event["usage"]) usage = event["usage"] as Record<string, unknown>;
      const choice = (event["choices"] as Record<string, unknown>[] | undefined)?.[0];
      const delta = choice?.["delta"] as Record<string, unknown> | undefined;
      const piece = typeof delta?.["content"] === "string" ? delta["content"] : "";
      if (piece !== "" && firstToken === null) firstToken = (performance.now() - started) / 1000;
      content += piece;
      if (typeof choice?.["finish_reason"] === "string") finishReason = choice["finish_reason"];
    }
  }
  const number = (value: unknown) => (typeof value === "number" ? value : null);
  return {
    content,
    firstToken,
    seconds: (performance.now() - started) / 1000,
    promptTokens: number(usage?.["prompt_tokens"]),
    completionTokens: number(usage?.["completion_tokens"]),
    cost: number(usage?.["cost"]) ?? 0,
    served,
    finishReason,
  };
}
