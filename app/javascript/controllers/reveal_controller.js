import { Controller } from "@hotwired/stimulus"

// Shows and hides one panel, and says so to assistive tech. A popover also closes on Escape or a click outside it.
export default class extends Controller {
  static targets = ["panel", "toggle"]
  static values = { popover: Boolean }

  connect() {
    this.closeOutside = (event) => { if (!this.element.contains(event.target)) this.close() }
    this.closeOnEscape = (event) => { if (event.key === "Escape") this.close() }
  }

  disconnect() {
    document.removeEventListener("click", this.closeOutside)
    document.removeEventListener("keydown", this.closeOnEscape)
  }

  toggle() {
    this.panelTarget.hidden ? this.open() : this.close()
  }

  open() {
    this.panelTarget.hidden = false
    if (this.hasToggleTarget) this.toggleTarget.setAttribute("aria-expanded", "true")
    this.panelTarget.querySelector("input, textarea, button")?.focus({ preventScroll: true })
    this.panelTarget.scrollIntoView({ block: "nearest", behavior: "smooth" })
    if (this.popoverValue) {
      document.addEventListener("click", this.closeOutside)
      document.addEventListener("keydown", this.closeOnEscape)
    }
  }

  close() {
    this.panelTarget.hidden = true
    if (this.hasToggleTarget) this.toggleTarget.setAttribute("aria-expanded", "false")
    document.removeEventListener("click", this.closeOutside)
    document.removeEventListener("keydown", this.closeOnEscape)
  }
}
