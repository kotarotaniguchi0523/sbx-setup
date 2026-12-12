// Shared SkillSpector false-positive baseline handling.
//
// The APM external-scanner contract does not let us pass SkillSpector's own
// `--baseline`, so callers apply this list to the SARIF that APM returns.
// A match is reported as suppressed and never gates or reaches Code Scanning.
import { existsSync, readFileSync } from "node:fs";

export function parseBaseline(file) {
  if (!existsSync(file)) return [];
  const entries = [];
  let cur = null;
  for (const raw of readFileSync(file, "utf8").split(/\r?\n/)) {
    const line = raw.replace(/#.*$/, "").trimEnd();
    if (!line.trim()) continue;
    const start = line.match(/^\s*-\s*([A-Za-z0-9_]+):\s*(.*)$/);
    if (start) {
      cur = { [start[1]]: unquote(start[2]) };
      entries.push(cur);
      continue;
    }
    const kv = line.match(/^\s+([A-Za-z0-9_]+):\s*(.*)$/);
    if (kv && cur) cur[kv[1]] = unquote(kv[2]);
  }
  return entries;
}

function unquote(value) {
  return String(value).replace(/^["']|["']$/g, "").trim();
}

export function globToRe(glob) {
  const re = glob
    .replace(/[.+^${}()|[\]\\]/g, "\\$&")
    .replace(/\*\*/g, "\u0000")
    .replace(/\*/g, "[^/]*")
    .replace(/\u0000/g, ".*")
    .replace(/\?/g, ".");
  return new RegExp(`^${re}$`);
}

export function toFinding(result) {
  const pl = ((result.locations || [])[0] || {}).physicalLocation || {};
  return {
    level: result.level || "?",
    rule: String(result.ruleId || "?").split("/").pop(),
    uri: (pl.artifactLocation || {}).uri || "",
    line: (pl.region || {}).startLine,
    msg: String((result.message || {}).text || "").replace(/\s+/g, " ").trim(),
  };
}

// Returns the matching baseline entry for a finding, or null.
export function matchBaseline(finding, entries) {
  for (const e of entries) {
    if (e.rule && e.rule !== finding.rule) continue;
    if (e.path && !globToRe(e.path).test(finding.uri)) continue;
    if (e.message && !finding.msg.toLowerCase().includes(e.message.toLowerCase())) continue;
    return e;
  }
  return null;
}

// Split SARIF results into active and baseline-suppressed findings.
export function splitFindings(results, entries) {
  const active = [];
  const suppressed = [];
  for (const result of results) {
    const finding = toFinding(result);
    const hit = matchBaseline(finding, entries);
    if (hit) suppressed.push({ ...finding, reason: hit.reason || "baseline" });
    else active.push(finding);
  }
  return { active, suppressed };
}

// Return a copy of the SARIF document with suppressed results removed.
export function filterSarif(sarif, entries) {
  return {
    ...sarif,
    runs: (sarif.runs || []).map((run) => ({
      ...run,
      results: (run.results || []).filter(
        (result) => !matchBaseline(toFinding(result), entries),
      ),
    })),
  };
}

// Merge multiple SARIF runs that share the same tool driver name and
// automationDetails.id into a single run per (tool, category) pair.
// GitHub Code Scanning rejects SARIF files containing multiple runs with
// the same tool and category.
export function mergeSarifRuns(runs) {
  const byKey = new Map();
  for (const run of runs || []) {
    const toolName = run?.tool?.driver?.name || "";
    const automationId = run?.automationDetails?.id || "";
    const key = `${toolName}\u0000${automationId}`;

    let state = byKey.get(key);
    if (!state) {
      const driver = run?.tool?.driver ? { ...run.tool.driver } : { name: toolName };
      delete driver.rules;
      const merged = {
        ...run,
        tool: { ...(run?.tool || {}), driver },
        results: [],
      };
      delete merged.artifacts;
      delete merged.invocations;
      state = {
        run: merged,
        rules: [],
        ruleById: new Map(),
        artifacts: [],
        artifactByUri: new Map(),
        invocations: [],
      };
      byKey.set(key, state);
    }

    const ruleIndexMap = new Map();
    const inRules = run?.tool?.driver?.rules || [];
    for (let i = 0; i < inRules.length; i++) {
      const rule = inRules[i];
      const id = rule?.id;
      if (id != null && state.ruleById.has(id)) {
        ruleIndexMap.set(i, state.ruleById.get(id));
      } else {
        const idx = state.rules.length;
        state.rules.push({ ...rule });
        if (id != null) state.ruleById.set(id, idx);
        ruleIndexMap.set(i, idx);
      }
    }

    const artifactIndexMap = new Map();
    const inArtifacts = run?.artifacts || [];
    for (let i = 0; i < inArtifacts.length; i++) {
      const artifact = inArtifacts[i];
      const uri = artifact?.location?.uri;
      if (uri != null && state.artifactByUri.has(uri)) {
        artifactIndexMap.set(i, state.artifactByUri.get(uri));
      } else {
        const idx = state.artifacts.length;
        state.artifacts.push({ ...artifact });
        if (uri != null) state.artifactByUri.set(uri, idx);
        artifactIndexMap.set(i, idx);
      }
    }

    if (Array.isArray(run?.invocations)) {
      state.invocations.push(...run.invocations);
    }

    for (const result of run?.results || []) {
      const cloned = { ...result };
      if (typeof cloned.ruleIndex === "number" && ruleIndexMap.has(cloned.ruleIndex)) {
        cloned.ruleIndex = ruleIndexMap.get(cloned.ruleIndex);
      }
      if (Array.isArray(cloned.locations) && artifactIndexMap.size > 0) {
        cloned.locations = cloned.locations.map((loc) => {
          const al = loc?.physicalLocation?.artifactLocation;
          if (al && typeof al.index === "number" && artifactIndexMap.has(al.index)) {
            return {
              ...loc,
              physicalLocation: {
                ...loc.physicalLocation,
                artifactLocation: { ...al, index: artifactIndexMap.get(al.index) },
              },
            };
          }
          return loc;
        });
      }
      state.run.results.push(cloned);
    }
  }

  return [...byKey.values()].map(({ run, rules, artifacts, invocations }) => {
    if (rules.length > 0) run.tool.driver.rules = rules;
    if (artifacts.length > 0) run.artifacts = artifacts;
    if (invocations.length > 0) run.invocations = invocations;
    return run;
  });
}
