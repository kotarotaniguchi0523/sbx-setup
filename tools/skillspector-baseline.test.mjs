import { test } from "node:test";
import assert from "node:assert/strict";
import { mergeSarifRuns } from "./skillspector-baseline.mjs";
import { isTimeoutOutput, planBatches, runBatches } from "./skills-verify.mjs";

test("mergeSarifRuns combines batches with the same tool and category into one run", () => {
  const batch1 = {
    tool: {
      driver: {
        name: "skillspector",
        version: "2.12.0",
        rules: [
          { id: "RULE-A", name: "RuleA" },
          { id: "RULE-B", name: "RuleB" },
        ],
      },
    },
    artifacts: [{ location: { uri: "skill-1/SKILL.md" } }],
    results: [
      {
        ruleId: "RULE-B",
        ruleIndex: 1,
        level: "warning",
        message: { text: "first finding" },
        locations: [{ physicalLocation: { artifactLocation: { uri: "skill-1/SKILL.md", index: 0 } } }],
      },
    ],
  };
  const batch2 = {
    tool: {
      driver: {
        name: "skillspector",
        version: "2.12.0",
        rules: [
          { id: "RULE-B", name: "RuleB" },
          { id: "RULE-C", name: "RuleC" },
        ],
      },
    },
    artifacts: [
      { location: { uri: "skill-1/SKILL.md" } },
      { location: { uri: "skill-2/SKILL.md" } },
    ],
    results: [
      {
        ruleId: "RULE-B",
        ruleIndex: 0,
        level: "warning",
        message: { text: "second finding" },
        locations: [{ physicalLocation: { artifactLocation: { uri: "skill-1/SKILL.md", index: 0 } } }],
      },
      {
        ruleId: "RULE-C",
        ruleIndex: 1,
        level: "error",
        message: { text: "third finding" },
        locations: [{ physicalLocation: { artifactLocation: { uri: "skill-2/SKILL.md", index: 1 } } }],
      },
    ],
  };

  const merged = mergeSarifRuns([batch1, batch2]);
  assert.equal(merged.length, 1);
  assert.deepEqual(
    merged[0].tool.driver.rules.map((r) => r.id),
    ["RULE-A", "RULE-B", "RULE-C"],
  );
  assert.deepEqual(
    merged[0].artifacts.map((a) => a.location.uri),
    ["skill-1/SKILL.md", "skill-2/SKILL.md"],
  );
  assert.equal(merged[0].results.length, 3);
  assert.equal(merged[0].results[0].ruleIndex, 1);
  assert.equal(merged[0].results[1].ruleIndex, 1);
  assert.equal(merged[0].results[2].ruleIndex, 2);
  assert.equal(merged[0].results[1].locations[0].physicalLocation.artifactLocation.index, 0);
  assert.equal(merged[0].results[2].locations[0].physicalLocation.artifactLocation.index, 1);
});

test("mergeSarifRuns keeps runs with distinct tool names or automationDetails.id separate", () => {
  const merged = mergeSarifRuns([
    { tool: { driver: { name: "apm" } }, results: [{ ruleId: "A" }] },
    { tool: { driver: { name: "skillspector" } }, results: [{ ruleId: "B" }] },
    {
      tool: { driver: { name: "skillspector" } },
      automationDetails: { id: "other/" },
      results: [{ ruleId: "C" }],
    },
  ]);

  assert.equal(merged.length, 3);
  assert.deepEqual(
    merged.map((r) => [r.tool.driver.name, r.automationDetails?.id || ""]),
    [
      ["apm", ""],
      ["skillspector", ""],
      ["skillspector", "other/"],
    ],
  );
});

test("planBatches isolates large multi-file skills and respects file and skill caps", () => {
  const counts = new Map([
    ["a", 3],
    ["b", 9],
    ["c", 1],
    ["d", 1],
    ["e", 6],
    ["f", 4],
    ["large", 43],
    ["g", 2],
  ]);
  const batches = planBatches([...counts.keys()], counts, { maxSkills: 5, maxFiles: 25 });
  assert.deepEqual(batches, [
    ["a", "b", "c", "d", "e"],
    ["f"],
    ["large"],
    ["g"],
  ]);
});

test("runBatches bisects a multi-skill batch on timeout and preserves all SARIF runs", () => {
  const seen = [];
  const result = runBatches(
    [["waza-interactive", "waza-talk", "yomiyasu"]],
    (names) => {
      seen.push(names);
      if (names.length > 1) {
        return { ok: false, timedOut: true, error: "timed out" };
      }
      return {
        ok: true,
        code: names[0] === "yomiyasu" ? 2 : 0,
        runs: [{ tool: { driver: { name: "skillspector" } }, results: [{ ruleId: names[0] }] }],
      };
    },
    { logFn: () => {} },
  );

  assert.equal(result.sarifValid, true);
  assert.equal(result.exitCode, 2);
  assert.equal(result.scannedCount, 3);
  assert.deepEqual(seen, [
    ["waza-interactive", "waza-talk", "yomiyasu"],
    ["waza-interactive", "waza-talk"],
    ["waza-interactive"],
    ["waza-talk"],
    ["yomiyasu"],
  ]);
  assert.deepEqual(
    result.mergedRuns.flatMap((r) => r.results.map((x) => x.ruleId)),
    ["waza-interactive", "waza-talk", "yomiyasu"],
  );
});

test("runBatches fails with exit 3 when a single-skill batch times out", () => {
  const result = runBatches(
    [["huge-skill"]],
    () => ({ ok: false, timedOut: true, error: "batch 1 (huge-skill) failed: exit 3" }),
    { logFn: () => {} },
  );
  assert.equal(result.sarifValid, false);
  assert.equal(result.exitCode, 3);
  assert.equal(result.scannedCount, 0);
  assert.match(result.auditError, /huge-skill/);
});

test("isTimeoutOutput detects APM SkillSpector timeout messages", () => {
  assert.equal(
    isTimeoutOutput("[x] External scanner 'skillspector' failed: SkillSpector timed out after 300s."),
    true,
  );
  assert.equal(isTimeoutOutput("invalid SARIF 2.1.0 document"), false);
});
