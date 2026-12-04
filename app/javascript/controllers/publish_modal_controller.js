import { Controller } from "@hotwired/stimulus"
import { isVisible, setVisible } from "controllers/visibility"

// Stimulus controller for the smart publication modal.
//
// When the user clicks "Publish", this fetches metadata readiness from the
// server and displays a modal with a checklist and inline fix fields.
//
// Values:
//   check-url  — GET endpoint returning readiness JSON
//   publish-url — PATCH endpoint to publish the document
//   csrf-token  — Rails CSRF token for form submission
export default class PublishModalController extends Controller {
  static targets = [
    "modal", "backdrop", "checklist", "fixFields", "publishBtn",
    "creatorName", "contactName", "contactEmail", "contactType",
    "advisory", "advisoryList"
  ]

  static values = {
    checkUrl: String,
    publishUrl: String,
    csrfToken: String
  }

  // Fetch readiness and show the modal. A baseline control's priority is
  // optional (#1357), so it never blocks the modal.
  async open() {
    try {
      const response = await fetch(this.checkUrlValue, {
        headers: { "Accept": "application/json" }
      })
      const data = await response.json()

      const checks = data.checks || {}
      if (checks.parameters_customized === false) {
        this.showParameterWarning(data)
        return
      }

      this.renderModal(data)
      // #1047 — through the class, so the markup can express "hidden" as one
      // too. Setting an inline display would work but leave .sparc-d-none on the
      // element as dead weight, with two sources of truth for one state.
      setVisible(this.modalTarget, true)
      setVisible(this.backdropTarget, true)
      document.body.style.overflow = "hidden"
    } catch (error) {
      console.error("Failed to check publication readiness:", error)
      alert("Failed to check publication readiness. Please try again.")
    }
  }

  // Show a blocking modal when parameters have not been customized.
  showParameterWarning(data) {
    const existing = document.getElementById("parameter-warning-modal")
    if (existing) existing.remove()
    const existingBackdrop = document.getElementById("parameter-warning-backdrop")
    if (existingBackdrop) existingBackdrop.remove()

    const errorMsg = (data.errors || []).find(e => e.match(/default catalog values/))
    const message = errorMsg
      ? `${errorMsg}.`
      : "Parameters still have default catalog values."

    const backdrop = document.createElement("div")
    backdrop.id = "parameter-warning-backdrop"
    backdrop.style.cssText = "position:fixed;top:0;left:0;width:100%;height:100%;background:rgba(0,0,0,0.5);z-index:1050;"

    const modal = document.createElement("div")
    modal.id = "parameter-warning-modal"
    modal.setAttribute("role", "dialog")
    modal.setAttribute("aria-modal", "true")
    modal.style.cssText = "position:fixed;top:50%;left:50%;transform:translate(-50%,-50%);z-index:1055;background:#fff;border-radius:0.75rem;padding:2rem;max-width:480px;width:90%;box-shadow:0 10px 40px rgba(0,0,0,0.3);"

    modal.innerHTML = `
      <div style="text-align:center;margin-bottom:1.25rem;">
        <svg width="48" height="48" fill="#e8a317" viewBox="0 0 16 16" style="margin-bottom:0.75rem;">
          <path d="M8.982 1.566a1.13 1.13 0 0 0-1.96 0L.165 13.233c-.457.778.091 1.767.98 1.767h13.713c.889 0 1.438-.99.98-1.767L8.982 1.566zM8 5c.535 0 .954.462.9.995l-.35 3.507a.552.552 0 0 1-1.1 0L7.1 5.995A.905.905 0 0 1 8 5zm.002 6a1 1 0 1 1 0 2 1 1 0 0 1 0-2z"/>
        </svg>
        <h5 style="margin:0 0 0.5rem;font-weight:600;color:#333;">Parameters Required</h5>
      </div>
      <p style="margin:0 0 1rem;color:#555;font-size:0.95rem;line-height:1.5;">
        ${message}
      </p>
      <p style="margin:0 0 1.5rem;color:#555;font-size:0.95rem;line-height:1.5;">
        All organization-defined parameters must be reviewed and customized before this baseline can be published.
      </p>
      <div style="text-align:center;">
        <button id="parameter-warning-ok-btn" type="button"
                class="sparc-action sparc-action--caution sparc-action--solid"
                style="min-width:180px;font-weight:500;">
          Return to Baseline
        </button>
      </div>
    `

    document.body.appendChild(backdrop)
    document.body.appendChild(modal)
    document.body.style.overflow = "hidden"

    const closeWarning = () => this.dismissModal(modal, backdrop)

    modal.querySelector("#parameter-warning-ok-btn").addEventListener("click", closeWarning)
    backdrop.addEventListener("click", closeWarning)
  }

  close() {
    setVisible(this.modalTarget, false)
    setVisible(this.backdropTarget, false)
    document.body.style.overflow = ""
  }

  // Remove a dynamically-injected warning modal + its backdrop and restore scroll.
  dismissModal(modal, backdrop) {
    modal.remove()
    backdrop.remove()
    document.body.style.overflow = ""
  }

  renderModal(data) {
    // Render checklist
    const checks = data.checks || {}
    let checklistHtml = ""

    checklistHtml += this.checkItem("Creator/Prepared-by role", checks.creator_role)
    checklistHtml += this.checkItem("Contact party", checks.contact_party)
    checklistHtml += this.checkItem("Responsible parties linked", checks.responsible_parties)
    checklistHtml += this.infoItem("Title", checks.title)
    checklistHtml += this.infoItem("OSCAL version", checks.oscal_version)

    this.checklistTarget.innerHTML = checklistHtml
    this.renderAdvisoryWarnings(data.advisory_warnings || [])

    // Show/hide inline fix fields
    const defaults = data.defaults || {}
    const needsFixes = !data.ready

    if (needsFixes) {
      setVisible(this.fixFieldsTarget, true)
      // Pre-fill from user profile defaults
      if (this.hasCreatorNameTarget)
        this.creatorNameTarget.value = defaults.creator_name || ""
      if (this.hasContactNameTarget)
        this.contactNameTarget.value = defaults.org_name || defaults.creator_name || ""
      if (this.hasContactEmailTarget)
        this.contactEmailTarget.value = defaults.org_email || defaults.creator_email || ""
      if (this.hasContactTypeTarget)
        this.contactTypeTarget.value = defaults.party_type || "organization"
    } else {
      setVisible(this.fixFieldsTarget, false)
    }

    // Update publish button state
    this.publishBtnTarget.textContent = data.ready ? "Confirm & Publish" : "Fix & Publish"
  }

  // #1235 — advisory only: these never change `ready` or the button. Built
  // with textContent because a message can quote content from the upload.
  renderAdvisoryWarnings(warnings) {
    if (!this.hasAdvisoryTarget || !this.hasAdvisoryListTarget) return

    this.advisoryListTarget.replaceChildren(...warnings.map(w => {
      const li = document.createElement("li")
      li.textContent = w.message
      return li
    }))
    setVisible(this.advisoryTarget, warnings.length > 0)
  }

  checkItem(label, ok) {
    const icon = ok ? "✅" : "❌"
    const cls = ok ? "text-success" : "text-danger fw-semibold"
    return `<div class="${cls}" style="margin-bottom: 0.35rem;">${icon} ${label}</div>`
  }

  infoItem(label, ok) {
    const icon = ok ? "ℹ️" : "⚠️"
    return `<div class="text-body-secondary" style="margin-bottom: 0.35rem;">${icon} ${label} ${ok ? "(set)" : "(will be auto-generated)"}</div>`
  }

  // Submits a real form so the BROWSER follows the server's redirect and shows
  // its flash. This used fetch() and then navigated: fetch followed the
  // redirect itself, the page it fetched consumed the flash, and the second
  // navigation rendered without it, so a refused publish ("needs approval",
  // "missing metadata") left the document in Draft with no reason shown.
  confirmPublish() {
    this.publishBtnTarget.disabled = true
    this.publishBtnTarget.textContent = "Publishing..."

    const form = document.createElement("form")
    form.method = "post"
    form.action = this.publishUrlValue
    form.dataset.turbo = "false"
    form.hidden = true

    const field = (name, value) => {
      const input = document.createElement("input")
      input.type = "hidden"
      input.name = name
      input.value = value
      form.appendChild(input)
    }
    field("_method", "PATCH")
    field("authenticity_token", this.csrfTokenValue)

    // Inline metadata fixes, when the fix fields are showing.
    for (const [name, value] of this.metadataFixes()) field(name, value)

    document.body.appendChild(form)
    form.submit()
  }

  // [name, value] pairs for the metadata the publish check found missing,
  // filled in the modal. Empty when the fix fields are hidden.
  metadataFixes() {
    const fields = []
    if (!isVisible(this.fixFieldsTarget)) return fields  // #1047 — computed, not the attribute

    const creatorName = this.hasCreatorNameTarget ? this.creatorNameTarget.value.trim() : ""
    const contactName = this.hasContactNameTarget ? this.contactNameTarget.value.trim() : ""
    const contactEmail = this.hasContactEmailTarget ? this.contactEmailTarget.value.trim() : ""
    const contactType = this.hasContactTypeTarget ? this.contactTypeTarget.value : "organization"

    if (creatorName) {
      fields.push(["metadata_fixes[roles]", JSON.stringify([
        { "id": "prepared-by", "title": creatorName }
      ])])
    }

    if (contactName) {
      const partyUuid = crypto.randomUUID()
      const party = {
        "uuid": partyUuid,
        "type": contactType,
        "name": contactName
      }
      if (contactEmail) party["email-addresses"] = [contactEmail]

      fields.push(
        ["metadata_fixes[parties]", JSON.stringify([party])],
        ["metadata_fixes[responsible_parties]", JSON.stringify([
          { "role-id": "prepared-by", "party-uuids": [partyUuid] }
        ])]
      )
    }
    return fields
  }

  scrollToMetadata() {
    this.close()
    const metadataSection = document.querySelector("[data-oscal-metadata-section]")
    if (metadataSection) {
      // #1306 — no smooth scroll when the system asks for less motion.
      metadataSection.scrollIntoView({ behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth", block: "start" })
      // Open the details element if collapsed
      const details = metadataSection.closest("details")
      if (details) details.open = true
    }
  }
}
