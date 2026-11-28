import assert from "node:assert/strict"
import { reviewIncompleteContrast } from "./incomplete-contrast.ts"

const gradient = "Element's background color could not be determined due to a background gradient"
const pseudo = "Element's background color could not be determined due to a pseudo element"

function node(target, messages, html = "<span></span>") {
  return { target, html, impact: "serious", messages }
}

function review(one) {
  return reviewIncompleteContrast([one])
}

const privacy = review(
  node("a", [gradient], '<a href="/privacy">Privacy</a>'),
)
assert.equal(privacy.allowed.length, 0, "a bare anchor is not the product link")
assert.equal(privacy.blocking[0].target, "a")

const product = review(
  node(".product-link", [gradient], '<a class="product-link" href="https://example.test">View product</a>'),
)
assert.equal(product.blocking.length, 0, "the product-link class stays allowed")
assert.equal(product.allowed[0].target, ".product-link")

const onlyAnchor = review(
  node("a", [gradient], '<a class="product-link" href="https://example.test">View product</a>'),
)
assert.equal(onlyAnchor.blocking.length, 0, "the only anchor is the product link")
assert.equal(onlyAnchor.allowed[0].target, "a")

const warning = review(
  node('.stage-card > .stage-warning', [pseudo], "<span>Check the leaves</span>"),
)
assert.equal(warning.allowed.length, 0, "an unreviewed stage-card descendant fails")
assert.equal(warning.blocking[0].target, ".stage-card > .stage-warning")

const reviewedStage = review(
  node('button[aria-label="Seedling"] > .stage-name', [pseudo]),
)
assert.equal(reviewedStage.blocking.length, 0)

const measured = review(
  node(".btn-primary", ["Element has insufficient color contrast of 2.54"]),
)
assert.equal(measured.allowed.length, 0, "a measured ratio is not an allowlisted cause")
assert.equal(measured.blocking[0].target, ".btn-primary")

const analyze = review(node(".btn-primary", [gradient]))
assert.equal(analyze.blocking.length, 0)

console.log("incomplete contrast selectors ok")
