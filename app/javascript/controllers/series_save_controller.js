import { Controller } from "@hotwired/stimulus"

// Saving an event that has later ones in its series first asks which of them the changes are for.
// The answers are submit buttons of the same form, so they save it (#79).
export default class extends Controller {
  static targets = ["dialog", "choice"]

  dialogTargetConnected(dialog) {
    dialog.hidden = false // rendered hidden for clients without script; closed, it stays out of sight
  }

  ask(event) {
    if (this.choiceTargets.includes(event.submitter)) return

    event.preventDefault()
    this.dialogTarget.showModal()
  }

  cancel() {
    this.dialogTarget.close()
  }
}
