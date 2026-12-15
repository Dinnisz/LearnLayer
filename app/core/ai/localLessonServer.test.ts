import { describe, expect, it } from "vitest";
import { localLessonServer } from "./aiGateway";

describe("localLessonServer", () => {
  const environment = {
    LEARNLAYER_LOCAL_LESSON_URL: "http://127.0.0.1:8080/v1",
    LEARNLAYER_LOCAL_LESSON_MODEL: "omni-edu-4b",
  };

  it("sends lessons to a server on this computer in a debug build", () => {
    expect(localLessonServer(environment, true)).toEqual({
      transport: { url: "http://127.0.0.1:8080/v1/chat/completions", bearer: "local", kind: "local" },
      model: "omni-edu-4b",
      everything: false,
    });
    expect(
      localLessonServer({ LEARNLAYER_LOCAL_LESSON_URL: "http://localhost:1234/v1/chat/completions" }, true),
    ).toEqual({
      transport: { url: "http://localhost:1234/v1/chat/completions", bearer: "local", kind: "local" },
      model: "local",
      everything: false,
    });
  });

  it("takes every chat call with LEARNLAYER_LOCAL_MODEL_SCOPE=all", () => {
    expect(localLessonServer({ ...environment, LEARNLAYER_LOCAL_MODEL_SCOPE: "all" }, true)?.everything).toBe(true);
  });

  it("never in a release build, without the variable, or to another computer", () => {
    expect(localLessonServer(environment, false)).toBeNull();
    expect(localLessonServer({}, true)).toBeNull();
    expect(localLessonServer({ LEARNLAYER_LOCAL_LESSON_URL: "https://example.com/v1" }, true)).toBeNull();
    expect(localLessonServer({ LEARNLAYER_LOCAL_LESSON_URL: "not a url" }, true)).toBeNull();
  });
});
