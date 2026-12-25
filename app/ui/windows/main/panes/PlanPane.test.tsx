// @vitest-environment jsdom
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, expect, test, vi } from "vitest";
import { LocalizationProvider } from "../../../i18n";
import { PlanPane } from "./PlanPane";

const model = {
  refresh: vi.fn(async () => {}),
  upgrade: vi.fn(),
  upgradeMonthly: vi.fn(),
  openAccountSite: vi.fn(),
  openProUpgrade: vi.fn(),
};
let plan = { id: "plus", status: "active" };

vi.mock("../../../account/accountStore", () => ({
  useAccount: () => ({
    state: { isSignedIn: true, email: "ana@escola.pt", banner: null, plans: [], snapshot: { plan } },
    model,
  }),
}));

beforeEach(() => vi.clearAllMocks());
afterEach(cleanup);

function show(id: string, status = "active") {
  plan = { id, status };
  render(
    <LocalizationProvider platform="windows" language="pt-PT">
      <PlanPane />
    </LocalizationProvider>,
  );
}

test("Plus has a button to Pro that never opens a second checkout", () => {
  show("plus");
  fireEvent.click(screen.getByRole("button", { name: "Passar a Pro" }));
  fireEvent.click(screen.getByRole("button", { name: "Mudar de plano" }));
  expect(model.openProUpgrade).toHaveBeenCalledTimes(2);
  expect(model.upgrade).not.toHaveBeenCalled();
  expect(model.upgradeMonthly).not.toHaveBeenCalled();
});

test("Pro and a Plus given by us have nothing to upgrade", () => {
  show("pro");
  expect(screen.queryByRole("button", { name: /Passar a Pro|Mudar de plano/ })).toBeNull();
  cleanup();
  show("plus", "comped");
  expect(screen.queryByRole("button", { name: /Passar a Pro|Mudar de plano/ })).toBeNull();
});
