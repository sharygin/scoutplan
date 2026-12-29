import { Controller } from "@hotwired/stimulus"
import { post } from "@rails/request.js"

// Time slots on the event form. Adding and renaming ask for a name in a <dialog> (#69).
export default class extends Controller {
  static targets = [ "list", "item", "heading", "eventShiftName", "dialog", "dialogLabel", "dialogInput",
    "cancelDialog", "cancelTitle", "cancelEffects", "cancelNotify", "cancelNote", "cancelKeep", "cancelConfirm" ];
  // picks: the time slots of each person going; closed: whether RSVPs are
  static values = { picks: Array, closed: Boolean, labels: Object };

  // The dialog is rendered hidden, for clients without script; a closed <dialog> stays out of
  // sight on its own.
  dialogTargetConnected(dialog) {
    dialog.hidden = false;
  }

  cancelDialogTargetConnected(dialog) {
    dialog.hidden = false;
  }

  // The jobs on the form are for these time slots, so they follow along (event-jobs)
  itemTargetConnected() {
    this.dispatch("changed");
  }

  addOption() {
    this.ask("New option", "", (name) => this.createOption(name));
  }

  async createOption(name) {
    const formData = new FormData();
    formData.append("event_shift[name]", name);
    formData.append("event_shift_counter", Date.now()); // counting them could give one just removed again

    await post("/event_shifts", { body: formData, responseKind: "turbo-stream" });
  }

  renameEventShifts() {
    this.ask("Name for these options", this.eventShiftNameTarget.value, (name) => {
      this.headingTarget.textContent = name;
      this.eventShiftNameTarget.value = name;
      this.dispatch("changed");
    });
  }

  renameOption(event) {
    const item = event.target.closest(".event-shift-item");
    const nameField = item.querySelector(".event-shift-name");

    this.ask("Rename option", nameField.value, (name) => {
      nameField.value = name;
      item.querySelector(".event-shift-display-name").textContent = name;
      this.dispatch("changed");
    });
  }

  // Asks first when people have picked it and others are left; without any left, those going still are
  removeOption(event) {
    const item = event.target.closest(".event-shift-item");
    const others = this.itemTargets.filter((other) => other !== item && !other.hidden);
    const picks = this.picksValue.filter((ids) => ids.includes(this.keyOf(item)));

    if (picks.length && others.length) {
      this.askToCancel(item, others, picks);
    } else {
      this.drop(item);
    }
  }

  // A saved option is marked for removal when the event saves; one added since, never saved,
  // just goes. (The `hidden` attribute, not the class: the chip's inline-block outranked the
  // class, so a removed option stayed on screen.)
  drop(item) {
    if (item.querySelector(".event-shift-id")?.value) {
      item.hidden = true;
      item.querySelector(".event-shift-destroy").value = "1";
    } else {
      item.remove();
    }
    this.dispatch("changed");
  }

  keyOf(item) {
    return item.querySelector(".event-shift-key").value;
  }

  nameOf(item) {
    return item.querySelector(".event-shift-name").value;
  }

  // Cancelling a time slot (#101)

  askToCancel(item, others, picks) {
    const shift = this.nameOf(item);
    const left = others.map((other) => this.keyOf(other));
    const keeping = picks.filter((ids) => ids.some((id) => left.includes(id))).length;
    const jobs = [...this.element.closest("form").querySelectorAll(".event-job-row")]
      .filter((row) => row.querySelector(".event-job-shift").value === this.keyOf(item) && row.querySelector(".event-job-destroy").value !== "true")
      .map((row) => row.querySelector(".event-job-name").value);
    const list = new Intl.ListFormat("en");

    this.cancelling = item;
    this.chosen = [this.cancelNotifyTarget.checked, this.cancelNoteTarget.value];
    this.cancelTitleTarget.textContent = this.label("title", { shift });
    this.cancelKeepTarget.textContent = this.label("keep", { shift });
    this.cancelConfirmTarget.textContent = this.label("cancel", { shift });
    this.cancelEffectsTarget.replaceChildren(
      ...this.effect(keeping, others.length > 1 ? "keep_several" : "keep", { others: this.nameOf(others[0]) }),
      ...this.effect(picks.length - keeping, this.closedValue ? "pending_closed" : "pending", { shift }),
      ...(jobs.length ? [this.item(this.label("jobs", { shift, jobs: list.format([...new Set(jobs)]) }))] : [])
    );
    this.cancelDialogTarget.showModal();
    this.cancelKeepTarget.focus();
  }

  // "3 people who picked only Morning go back to Pending", unless there are none
  effect(count, key, values) {
    if (count === 0) return [];

    const many = count === 1 ? "one" : "other";
    const people = document.createElement("b");
    people.textContent = this.label(`people_${many}`, { count });
    return [this.item(people, ` ${this.label(`${key}_${many}`, values)}`)];
  }

  item(...content) {
    const item = document.createElement("li");
    item.append(...content);
    return item;
  }

  label(key, values) {
    return Object.entries(values).reduce((text, [name, value]) => text.replaceAll(`%{${name}}`, value), this.labelsValue[key]);
  }

  cancelShift() {
    this.cancelDialogTarget.close();
    this.drop(this.cancelling);
  }

  // Also on Escape. The choices go back to what they were, as they may be about another time slot.
  keepShift() {
    [this.cancelNotifyTarget.checked, this.cancelNoteTarget.value] = this.chosen;
    this.cancelDialogTarget.close();
  }

  ignore() {}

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
