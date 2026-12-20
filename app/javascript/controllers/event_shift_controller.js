import { Controller } from "@hotwired/stimulus"
import { post } from "@rails/request.js"

// Time slots on the event form. Adding and renaming ask for a name in a <dialog> (#69).
export default class extends Controller {
  static targets = [ "list", "eventShiftName", "dialog", "dialogLabel", "dialogInput" ];

  // The dialog is rendered hidden, for clients without script; a closed <dialog> stays out of
  // sight on its own.
  dialogTargetConnected(dialog) {
    dialog.hidden = false;
  }

  addOption() {
    this.ask("New option", "", (name) => this.createOption(name));
  }

  async createOption(name) {
    const formData = new FormData();
    formData.append("event_shift[name]", name);
    formData.append("event_shift_counter", this.element.querySelectorAll(".event-shift-item").length);

    await post("/event_shifts", { body: formData, responseKind: "turbo-stream" });
  }

  renameEventShifts() {
    this.ask("Name for these options", this.eventShiftNameTarget.value, (name) => {
      this.element.querySelector("#event_shift_switch .label-text").textContent = name;
      this.eventShiftNameTarget.value = name;
    });
  }

  renameOption(event) {
    const item = event.target.closest(".event-shift-item");
    const nameField = item.querySelector(".event-shift-name");

    this.ask("Rename option", nameField.value, (name) => {
      nameField.value = name;
      item.querySelector(".event-shift-display-name").textContent = name;
    });
  }

  removeOption(event) {
    const shiftElem = event.target.closest(".event-shift-item");
    shiftElem.classList.toggle("hidden", true);
    shiftElem.querySelector(".event-shift-destroy").value = "1";
  }

  // The dialog

  ask(label, value, onSave) {
    this.onSave = onSave;
    this.dialogLabelTarget.textContent = label;
    this.dialogInputTarget.value = value;
    this.dialogTarget.showModal();
    this.dialogInputTarget.select();
  }

  save() {
    const name = this.dialogInputTarget.value.trim();
    if (!name) { return; }

    this.dialogTarget.close();
    this.onSave?.(name);
  }

  cancel() {
    this.dialogTarget.close();
  }
}
