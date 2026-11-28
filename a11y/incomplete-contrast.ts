// Reviewed targets axe files as incomplete color-contrast because it cannot
// resolve the background. The 2026-11 heuristic review covers the header
// gradient and the stage-card pseudo-element. The NES-176 axe-results
// artifact (run 46155251772) adds the Analyze gradient, the summary
// gradient, and the product-link gradient. A serious or critical node
// outside this list fails the gate.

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
  reason: string
  match: (target: string) => boolean
}

export const incompleteContrastAllowlist: readonly AllowRule[] = [
  {
    reason:
      "header h1 background-clip gradient (heuristic review 2026-11)",
    match: (target) => target === "h1",
  },
  {
    reason:
      "stage-card ::before gradient overlay (heuristic review 2026-11)",
    match: (target) =>
      target.includes(".stage-card") ||
      target.startsWith('button[data-selected="true"]'),
  },
  {
    reason: "Analyze button background gradient (NES-176 axe-results)",
    match: (target) => target === ".btn-primary",
  },
  {
    reason: "summary heading on a gradient panel (NES-176 axe-results)",
    match: (target) => target === "h3",
  },
  {
    reason: "summary text on a gradient panel (NES-176 axe-results)",
    match: (target) => target === ".analysis-summary > p",
  },
  {
    reason: "product link background gradient (NES-176 axe-results)",
    match: (target) => target === "a",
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
    const unresolved = node.messages.some((message) =>
      message.includes(undetermined),
    )
    const rule = incompleteContrastAllowlist.find((item) =>
      item.match(node.target),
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
