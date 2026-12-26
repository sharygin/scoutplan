import { Controller } from "@hotwired/stimulus"

// The event form's note of who would be asked: loads it again whenever a tag is picked or removed, or
// the event starts or stops asking for RSVPs (#61)
export default class extends Controller {
  static targets = [ "frame" ];
  static values = { url: String };

  connect() {
    this.update = this.update.bind(this);
    this.form = this.element.closest("form");
    this.last = this.query;

    // a picked tag's label is shown and a new tag's is added, whichever way it was done
    this.observer = new MutationObserver(this.update);
    this.observer.observe(document.getElementById("tag_tag_field"), { subtree: true, childList: true, attributeFilter: [ "class" ] });
    this.form?.addEventListener("change", this.update);
  }

  disconnect() {
    this.observer.disconnect();
    this.form?.removeEventListener("change", this.update);
  }

  update() {
    const query = this.query;
    if (query === this.last) return;

    this.last = query;
    this.frameTarget.src = `${this.urlValue}?${query}`;
  }

  get query() {
    const query = new URLSearchParams();
    document.querySelectorAll("#tags_popup input[type=checkbox]:checked").forEach((box) => query.append("tags[]", box.value));
    query.append("requires_rsvp", !!this.form?.querySelector("input[type=checkbox][name='event[requires_rsvp]']")?.checked);
    return query.toString();
  }
}
