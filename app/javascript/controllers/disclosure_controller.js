import { Controller } from "@hotwired/stimulus"

// M11: more ways to close a <details> disclosure (the patient's account menu in the header). The browser already
// opens and closes it on a click, Enter or Space on its <summary>, with or without JavaScript; this controller only
// adds Esc, a click outside it, and closing before Turbo keeps a copy of the page (so Back does not show it open).
//
// The listeners are on document (data-action "...@document" in app/views/layouts/_header.html.slim), so Esc works
// wherever the focus is, and Stimulus removes them when the element leaves the page.
export default class extends Controller {
  close() {
    this.element.open = false
  }

  // Esc closes it. If the focus was inside (on the summary or a button in the card), it goes back to the summary,
  // so a keyboard user is not left on an element that just disappeared.
  closeOnEscape() {
    if (!this.element.open) return

    const focusWasInside = this.element.contains(document.activeElement)
    this.close()
    if (focusWasInside) this.element.querySelector("summary").focus()
  }

  // A click on the summary is the browser's own toggle, and a click in the card must not close it.
  closeOnClickOutside(event) {
    if (this.element.open && !this.element.contains(event.target)) this.close()
  }
}
