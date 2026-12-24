import { Controller } from "@hotwired/stimulus"

// A message that fades out by itself. Once it has, it is taken off the page, where it would
// otherwise still cover what is under it.
export default class extends Controller {
  dismiss() {
    this.element.remove()
  }
}
