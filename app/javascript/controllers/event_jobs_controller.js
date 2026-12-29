import { Controller } from "@hotwired/stimulus"

// Jobs on the event form (#4). Each job is a chip; adding or editing one opens a <dialog> for its
// name, how many, who can do it and, on an event with time slots, which of those it is for (#101).
// A chip holds a row of hidden fields for each time slot, or a single one for the whole event, whose
// key for the time slot is blank.
export default class extends Controller {
  static targets = [ "list", "item", "template", "rowTemplate", "told", "dialog", "dialogTitle", "nameInput", "neededInput", "audienceInput",
    "shifts", "shiftsName", "shiftList", "shiftTemplate" ];
  static values = { labels: Object };

  // The dialog is rendered hidden, for clients without script; a closed <dialog> stays out of
  // sight on its own.
  dialogTargetConnected(dialog) {
    dialog.hidden = false;
  }

  add() {
    this.editing = null;
    this.open(this.labelsValue.new, { name: "", needed: 1, audience: "anyone", keys: this.shifts.map((shift) => shift.key) });
  }

  edit(event) {
    this.editing = event.target.closest(".event-job-item");
    const rows = this.rowsOf(this.editing);
    this.open(this.labelsValue.edit, {
      name: this.field(rows[0], "name").value,
      needed: this.field(rows[0], "needed").value,
      audience: this.field(rows[0], "audience").value,
      keys: rows.map((row) => this.keyOf(row))
    });
  }

  remove(event) {
    const item = event.target.closest(".event-job-item");
    this.rowsOf(item).forEach((row) => this.removeRow(row, { tell: true }));
    this.tidy(item);
    this.showTold();
  }

  open(title, job) {
    this.dialogTitleTarget.textContent = title;
    this.nameInputTarget.value = job.name;
    this.neededInputTarget.value = job.needed;
    this.audienceInputTarget.value = job.audience;
    this.offerShifts(job.keys);
    this.dialogTarget.showModal();
    this.nameInputTarget.select();
  }

  offerShifts(keys) {
    this.shiftsTarget.hidden = this.shifts.length === 0;
    this.shiftsNameTarget.textContent = this.form.querySelector("[name='event[shift_name]']")?.value || "";
    this.shiftListTarget.replaceChildren(...this.shifts.map((shift) => {
      const choice = this.shiftTemplateTarget.content.firstElementChild.cloneNode(true);
      choice.querySelector("input").value = shift.key;
      choice.querySelector("input").checked = keys.includes(shift.key);
      choice.querySelector("span").textContent = shift.name;
      return choice;
    }));
  }

  save() {
    const name = this.nameInputTarget.value.trim();
    if (name === "") return;

    const needed = Math.max(1, parseInt(this.neededInputTarget.value, 10) || 1);
    const audience = this.audienceInputTarget.value;
    const keys = [...this.shiftListTarget.querySelectorAll("input:checked")].map((input) => input.value);
    const item = this.editing || this.newItem();

    this.fitRows(item, keys.length ? keys : [""]);
    this.rowsOf(item).forEach((row) => {
      this.field(row, "name").value = name;
      this.field(row, "needed").value = needed;
      this.field(row, "audience").value = audience;
    });
    this.render(item);
    this.showTold();

    this.editing = null;
    this.dialogTarget.close();
  }

  cancel() {
    this.editing = null;
    this.dialogTarget.close();
  }

  // A row for each time slot. Going from the whole event to time slots or back, one of the rows is
  // changed rather than replaced, so that the event can tell it's the same job and keep its people.
  fitRows(item, keys) {
    const position = this.rowsOf(item).length ? this.field(this.rowsOf(item)[0], "position").value : this.itemTargets.length;
    const spare = this.rowsOf(item).filter((row) => !keys.includes(this.keyOf(row)));
    const missing = keys.filter((key) => !this.rowsOf(item).some((row) => this.keyOf(row) === key));
    const sameJob = spare.length > 0 && (keys[0] === "" || this.keyOf(spare[0]) === "");

    if (sameJob) this.field(spare.shift(), "shift").value = missing.shift();
    spare.forEach((row) => this.removeRow(row, { tell: !sameJob }));
    missing.forEach((key) => {
      const row = this.removedRow(item, key) || this.newRow(item);
      this.field(row, "shift").value = key;
      this.field(row, "position").value = position;
    });
  }

  // One unchecked before and not saved yet
  removedRow(item, key) {
    const row = [...item.querySelectorAll(".event-job-row")].find((other) => this.removed(other) && this.keyOf(other) === key);
    if (!row) return null;

    this.field(row, "destroy").value = "false";
    delete row.dataset.tell;
    return row;
  }

  newItem() {
    this.listTarget.append(this.templateTarget.content.firstElementChild.cloneNode(true));
    return this.listTarget.lastElementChild;
  }

  newRow(item) {
    this.rowCount = (this.rowCount || 0) + 1;
    item.insertAdjacentHTML("beforeend", this.rowTemplateTarget.innerHTML.replaceAll("NEW_JOB", `${Date.now()}${this.rowCount}`));
    return item.lastElementChild;
  }

  removeRow(row, { tell = false } = {}) {
    if (!this.field(row, "id")) return row.remove();

    this.field(row, "destroy").value = "true";
    if (tell) row.dataset.tell = "true";
  }

  // The time slots on the form have changed. A job for one that is gone goes too, unless it was the last:
  // then the job is for the whole event.
  followShifts() {
    const keys = this.shifts.map((shift) => shift.key);
    this.itemTargets.forEach((item) => {
      const gone = this.rowsOf(item).filter((row) => this.keyOf(row) !== "" && !keys.includes(this.keyOf(row)));
      if (keys.length === 0 && gone.length) this.field(gone.shift(), "shift").value = "";
      gone.forEach((row) => this.removeRow(row));
      this.tidy(item);
    });
  }

  tidy(item) {
    if (this.rowsOf(item).length) {
      this.render(item);
    } else if (item.querySelector(".event-job-row")) {
      item.hidden = true;
    } else {
      item.remove();
    }
  }

  render(item) {
    const row = this.rowsOf(item)[0];
    const keys = this.rowsOf(item).map((other) => this.keyOf(other));
    const set = (part, text) => { item.querySelector(`.event-job-${part}`).textContent = text; };

    set("text", this.labelsValue.label.replace("%{name}", this.field(row, "name").value).replace("%{count}", this.field(row, "needed").value));
    set("shifts", this.shifts.filter((shift) => keys.includes(shift.key)).map((shift) => shift.name).join(", "));
    set("note", this.labelsValue[this.field(row, "audience").value] || "");
  }

  // Those confirmed for a job that is removed hear about it, so say so
  showTold() {
    const rows = [...this.listTarget.querySelectorAll(".event-job-row[data-tell]")].filter((row) => JSON.parse(row.dataset.told).length);
    this.toldTarget.replaceChildren(...rows.map((row) => {
      const line = document.createElement("p");
      const names = new Intl.ListFormat("en").format(JSON.parse(row.dataset.told));
      line.textContent = this.labelsValue.told.replace("%{names}", names).replace("%{job}", row.dataset.label);
      return line;
    }));
  }

  get form() {
    return this.element.closest("form");
  }

  // The time slots on the form as it is now: saved ones by their id, new ones by a made-up key
  get shifts() {
    return [...this.form.querySelectorAll(".event-shift-item")].filter((item) => !item.hidden)
      .map((item) => ({ key: item.querySelector(".event-shift-key").value, name: item.querySelector(".event-shift-name").value }));
  }

  // Leaves out those being removed
  rowsOf(item) {
    return [...item.querySelectorAll(".event-job-row")].filter((row) => !this.removed(row));
  }

  removed(row) {
    return this.field(row, "destroy").value === "true";
  }

  keyOf(row) {
    return this.field(row, "shift").value;
  }

  field(row, name) {
    return row.querySelector(`.event-job-${name}`);
  }
}
