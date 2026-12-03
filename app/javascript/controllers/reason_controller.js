import { Controller } from "@hotwired/stimulus"

// Fits the detail box to the picked reason, and asks for words when the reason needs them.
export default class extends Controller {
  static targets = ["detail"]

  pick({ target }) {
    this.detailTarget.placeholder = target.dataset.placeholder
    this.detailTarget.required = target.dataset.required === "true"
    this.detailTarget.focus()
  }
}
