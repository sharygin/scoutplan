import { Controller } from "@hotwired/stimulus"

// The tag manager: selecting tags in the list to merge or delete, and its dialogs
export default class extends Controller {
  static targets = [ "box", "count", "mergeButton", "deleteButton", "mergeDialog", "deleteDialog", "name" ];

  start() {
    this.element.toggleAttribute("data-selecting", true);
    this.update();
  }

  stop() {
    this.boxTargets.forEach((box) => { box.checked = false; });
    this.element.toggleAttribute("data-selecting", false);
  }

  update() {
    const count = this.selected.length;
    this.countTarget.textContent = `${count} ${this.countTarget.dataset.label}`;
    this.mergeButtonTarget.disabled = count < 2;
    this.deleteButtonTarget.disabled = count < 1;
  }

  // Suggests the name that's used the most
  askMerge() {
    const most = this.selected.reduce((a, b) => (Number(b.dataset.uses) > Number(a.dataset.uses) ? b : a));
    this.nameTarget.value = most.dataset.name;
    this.mergeDialogTarget.showModal();
    this.nameTarget.select();
  }

  askDelete() {
    this.deleteDialogTarget.showModal();
  }

  close({ currentTarget }) {
    currentTarget.closest("dialog").close();
  }

  // Before Turbo updates the page in place: a dialog it closes that way still blocks the page
  submitting() {
    this.element.querySelectorAll("dialog[open]").forEach((dialog) => dialog.close());
  }

  save({ currentTarget }) {
    currentTarget.form.requestSubmit();
  }

  // Enter on a checkbox would otherwise submit the form
  ignore() {}

  get selected() {
    return this.boxTargets.filter((box) => box.checked);
  }
}
