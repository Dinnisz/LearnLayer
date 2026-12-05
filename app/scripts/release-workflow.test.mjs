// Ronda 2, R3/M4: the release workflow signs and publishes the update every installed app trusts.
import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

const workflow = readFileSync(new URL("../../.github/workflows/release.yml", import.meta.url), "utf8").replace(
  /\r\n/g,
  "\n",
);

/** The text of each job under `jobs:`, by name. */
function jobs(text) {
  const body = text.slice(text.indexOf("\njobs:\n") + "\njobs:\n".length);
  const found = {};
  let name = null;
  for (const line of body.split("\n")) {
    const header = /^ {2}([A-Za-z0-9_-]+):\s*$/.exec(line);
    if (header) {
      name = header[1];
      found[name] = "";
    } else if (name) {
      found[name] += line + "\n";
    }
  }
  return found;
}

describe("release workflow", () => {
  const all = jobs(workflow);

  it("finds the jobs", () => {
    expect(Object.keys(all)).toEqual(expect.arrayContaining(["windows", "macos", "publish"]));
  });

  it("runs every job that reads a secret in the protected release environment", () => {
    for (const [name, text] of Object.entries(all)) {
      if (text.includes("secrets.")) expect(text, name).toMatch(/^ {4}environment: release$/m);
    }
  });

  it("pins every action to a full commit", () => {
    const uses = [...workflow.matchAll(/^\s*-?\s*uses:\s*(\S+)/gm)].map((match) => match[1]);
    expect(uses.length).toBeGreaterThan(0);
    for (const action of uses) expect(action).toMatch(/^[\w.-]+\/[\w.-]+(\/[\w./-]+)?@[0-9a-f]{40}$/);
  });

  it("installs tools at a fixed version", () => {
    for (const match of workflow.matchAll(/cargo install ([^\n]+)/g)) expect(match[1]).toMatch(/--version \S+/);
  });
});
