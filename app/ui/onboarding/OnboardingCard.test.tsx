// @vitest-environment jsdom
import { cleanup, fireEvent, render } from "@testing-library/react";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import {
  OnboardingCoordinator,
  OnboardingStore,
  memoryKeyValueStore,
  type OnboardingStep,
} from "@core/onboarding/onboarding";
import { LocalizationProvider } from "../i18n";
import { OnboardingCard, onboardingMutedKey } from "./OnboardingCard";

vi.mock("../voice/VoicePlanet", () => ({ VoicePlanet: () => null }));
beforeEach(() => {
  vi.stubGlobal("matchMedia", () => ({ matches: true, addEventListener: () => {}, removeEventListener: () => {} }));
  localStorage.setItem(onboardingMutedKey, "1");
});
afterEach(() => {
  cleanup();
  localStorage.clear();
  vi.unstubAllGlobals();
});

function show(step: OnboardingStep, platform: "macos" | "windows", language: "pt-PT" | "en") {
  localStorage.setItem("appLanguage", language);
  const coordinator = new OnboardingCoordinator(new OnboardingStore(memoryKeyValueStore(), platform));
  coordinator.begin();
  coordinator.state.current = step;
  const view = render(
    <LocalizationProvider platform={platform} language={language}>
      <OnboardingCard coordinator={coordinator} />
    </LocalizationProvider>,
  );
  return { ...view, coordinator };
}

test.each(["macos", "windows"] as const)("the %s shortcut only confirms the exercise until Continue", (platform) => {
  const { container, getByText } = show("tryIt", platform, "en");
  const sample = container.querySelector(".onboarding-sample")!;
  fireEvent.click(sample);
  expect(sample.classList.contains("verified")).toBe(false);
  fireEvent.keyDown(window, { key: "Alt", altKey: true });
  expect(container.querySelector(".onboarding-keycap.down")).toBeTruthy();
  fireEvent.click(sample, { altKey: true });
  fireEvent.keyUp(window, { key: "Alt" });
  expect(sample.classList.contains("verified")).toBe(true);
  expect(container.querySelector(".stage")).toBeNull();
  expect(container.querySelector(".onboarding-demo")).toBeNull();
  fireEvent.click(getByText("Continue"));
  expect(getByText("Pick a colour")).toBeTruthy();
});

test.each(["pt-PT", "en"] as const)("only %s voices are offered and the choice is saved", (language) => {
  const { container, getByText } = show("voice", "windows", language);
  const english = language === "en";
  expect([...container.querySelectorAll(".onboarding-voice strong")].map((el) => el.textContent)).toEqual(
    english ? ["Luna", "Orion", "Kai", "Nova"] : ["Aurora", "Atlas"],
  );
  expect(container.querySelector(".onboarding-economy")?.closest("button")?.textContent?.startsWith("Nova")).toBe(
    english ? true : undefined,
  );
  fireEvent.click(getByText(english ? "Nova" : "Atlas"));
  expect(localStorage.getItem(english ? "tutorVoice.en" : "tutorVoice.pt")).toBe(english ? "kokoro-us" : "charon-pt");
});

test.each(["macos", "windows"] as const)("the %s plan screen finishes without opening a document", (platform) => {
  const popup = vi.spyOn(window, "open").mockReturnValue(window);
  const { getByText, coordinator } = show("plan", platform, "en");
  fireEvent.click(getByText("Finish"));
  expect(coordinator.state.finished).toBe(true);
  expect(coordinator.isActive).toBe(false);
  expect(popup).not.toHaveBeenCalled();
});
