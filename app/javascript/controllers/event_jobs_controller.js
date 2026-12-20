import { Controller } from "@hotwired/stimulus"

// Jobs on the event form (#4). Each job is a chip carrying its nested attributes in hidden
// fields; adding or editing one opens a <dialog> for its name, how many, and who can do it.
export default class extends Controller {
  static targets = [ "list", "item", "template", "dialog", "dialogTitle", "nameInput", "neededInput", "audienceInput" ];
  static values = { labels: Object };

  // The dialog is rendered hidden, for clients without script; a closed <dialog> stays out of
  // sight on its own.
  dialogTargetConnected(dialog) {
    dialog.hidden = false;
  }

  add() {
    this.editing = null;
    this.open(this.labelsValue.new, { name: "", needed: 1, audience: "anyone" });
  }

  edit(event) {
    this.editing = event.target.closest(".event-job-item");
    this.open(this.labelsValue.edit, {
      name: this.field(this.editing, "name").value,
      needed: this.field(this.editing, "needed").value,
      audience: this.field(this.editing, "audience").value
    });
  }

  remove(event) {
    const item = event.target.closest(".event-job-item");
    if (this.field(item, "id")) {
      this.field(item, "destroy").value = "true";
      item.hidden = true;
    } else {
      item.remove();
    }
  }

  open(title, job) {
    this.dialogTitleTarget.textContent = title;
    this.nameInputTarget.value = job.name;
    this.neededInputTarget.value = job.needed;
    this.audienceInputTarget.value = job.audience;
    this.dialogTarget.showModal();
    this.nameInputTarget.select();
  }

  save() {
    const name = this.nameInputTarget.value.trim();
    if (name === "") return;

    const needed = Math.max(1, parseInt(this.neededInputTarget.value, 10) || 1);
    const audience = this.audienceInputTarget.value;
    const item = this.editing || this.newItem();

    this.field(item, "name").value = name;
    this.field(item, "needed").value = needed;
    this.field(item, "audience").value = audience;
    this.render(item, name, needed, audience);

    this.editing = null;
    this.dialogTarget.close();
  }

  cancel() {
    this.editing = null;
    this.dialogTarget.close();
  }

  newItem() {
    const html = this.templateTarget.innerHTML.replaceAll("NEW_JOB", `${Date.now()}`);
    this.listTarget.insertAdjacentHTML("beforeend", html);
    const item = this.listTarget.lastElementChild;
    this.field(item, "position").value = this.itemTargets.length;
    return item;
  }

  render(item, name, needed, audience) {
    item.querySelector(".event-job-text")?.remove();
    const text = document.createElement("span");
    text.className = "event-job-text";
    text.textContent = this.labelsValue.label.replace("%{name}", name).replace("%{count}", needed);
    item.querySelector(".event-job-label").prepend(text);
    item.querySelector(".event-job-note").textContent = this.labelsValue[audience] || "";
  }

  field(item, name) {
    return item.querySelector(`.event-job-${name}`);
  }
}
