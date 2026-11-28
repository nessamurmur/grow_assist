// Exact axe targets whose background axe cannot resolve. A serious or
// critical color-contrast node with any other target fails the gate.
// The header gradient and the listed stage-card nodes are from the
// 2026-11 heuristic review. The Analyze button, summary, and product
// link are from the NES-176 axe-results artifact (run 46155251772).
// A bare "a" is not the product link: that target is whatever single
// anchor the page has.

export type IncompleteContrastNode = {
  target: string
  html: string
  impact: string | null
  messages: string[]
}

export type ReviewedContrast = {
  target: string
  reason: string
}

export type BlockedContrast = {
  target: string
  html: string
  detail: string
}

export type IncompleteContrastReview = {
  allowed: ReviewedContrast[]
  blocking: BlockedContrast[]
}

type AllowRule = {
  target: string
  cause: string
  reason: string
}

const stage =
  "stage-card ::before gradient overlay (heuristic review 2026-11)"

const stageTargets = [
  'button[data-selected="true"] > .stage-name',
  'button[data-selected="true"] > .stage-vpd',
  'button[data-selected="true"] > .stage-details > span:nth-child(1)',
  'button[data-selected="true"] > .stage-details > span:nth-child(2)',
  '.stage-card[data-selected="false"]:nth-child(1) > .stage-name',
  '.stage-card[data-selected="false"]:nth-child(1) > .stage-vpd',
  '.stage-card[data-selected="false"]:nth-child(1) > .stage-details > span:nth-child(1)',
  '.stage-card[data-selected="false"]:nth-child(1) > .stage-details > span:nth-child(2)',
  '.stage-card[data-selected="false"]:nth-child(2) > .stage-name',
  '.stage-card[data-selected="false"]:nth-child(2) > .stage-vpd',
  '.stage-card[data-selected="false"]:nth-child(2) > .stage-details > span:nth-child(1)',
  '.stage-card[data-selected="false"]:nth-child(2) > .stage-details > span:nth-child(2)',
  '.stage-card[data-selected="false"]:nth-child(3) > .stage-name',
  '.stage-card[data-selected="false"]:nth-child(3) > .stage-vpd',
  '.stage-card[data-selected="false"]:nth-child(3) > .stage-details > span:nth-child(1)',
  '.stage-card[data-selected="false"]:nth-child(3) > .stage-details > span:nth-child(2)',
]

export const incompleteContrastAllowlist: readonly AllowRule[] = [
  {
    target: "h1",
    cause: "gradient",
    reason: "header h1 background-clip gradient (heuristic review 2026-11)",
  },
  ...stageTargets.map((target) => ({
    target,
    cause: "pseudo",
    reason: stage,
  })),
  {
    target: ".btn-primary",
    cause: "gradient",
    reason: "Analyze button background gradient (NES-176 axe-results)",
  },
  {
    target: "h3",
    cause: "gradient",
    reason: "summary heading on a gradient panel (NES-176 axe-results)",
  },
  {
    target: ".analysis-summary > p",
    cause: "gradient",
    reason: "summary text on a gradient panel (NES-176 axe-results)",
  },
  {
    target: ".product-link",
    cause: "gradient",
    reason: "product link background gradient (NES-176 axe-results)",
  },
]

const undetermined = "could not be determined"

export function reviewIncompleteContrast(
  nodes: IncompleteContrastNode[],
): IncompleteContrastReview {
  const allowed: ReviewedContrast[] = []
  const blocking: BlockedContrast[] = []
  for (const node of nodes) {
    const serious = node.impact === "serious" || node.impact === "critical"
    if (!serious) continue
    const rule = incompleteContrastAllowlist.find(
      (item) => item.target === node.target,
    )
    const unresolved = node.messages.some(
      (message) =>
        message.includes(undetermined) &&
        rule !== undefined &&
        message.includes(rule.cause),
    )
    if (unresolved && rule) {
      allowed.push({ target: node.target, reason: rule.reason })
      continue
    }
    const detail = node.messages.filter((message) => message !== "").join(" ")
    blocking.push({
      target: node.target,
      html: node.html,
      detail: detail || node.impact || "incomplete",
    })
  }
  return { allowed, blocking }
}

export function incompleteContrastReport(
  review: IncompleteContrastReview,
): string {
  const lines = ["incomplete color-contrast"]
  if (review.allowed.length === 0 && review.blocking.length === 0) {
    lines.push("none")
  }
  for (const row of review.allowed) {
    lines.push(`allowed\t${row.target}\t${row.reason}`)
  }
  for (const row of review.blocking) {
    lines.push(`blocking\t${row.target}\t${row.detail}\t${row.html}`)
  }
  return lines.join("\n") + "\n"
}
