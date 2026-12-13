import { test } from "node:test";
import assert from "node:assert/strict";
import { mergeSarifRuns } from "./skillspector-baseline.mjs";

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
