import { Controller } from "@hotwired/stimulus"

// Keeps the keyboard focus on a Schedule cell after it opens or closes a time (advisor's check of PR #54).
//
// Turbo disables the button while its form is sent (data-turbo-submits-with), and a browser moves the focus to
// <body> when the focused element becomes disabled, so the stable ids alone could not keep it. So: remember the
// id of the button that was sent, and once the Turbo Stream that morphs its cell has rendered, focus that id again.
// A cell's button keeps one id whether it opens or closes, so this is the same cell in its new state. When the cell
// has no button any more (a patient booked the time a moment ago), focus the cell itself, so the user keeps their
// place. Only the stream whose target is that cell counts: the status line's stream renders first, while the old
// button is still in the page.
export default class extends Controller {
  // turbo:submit-start, from a form inside this element. "slot-2026-12-14-0900-button" -> its cell "slot-2026-12-14-0900".
  remember(event) {
    this.buttonId = event.detail.formSubmission.submitter?.id || null
    this.cellId = this.buttonId?.replace(/-button$/, "") || null
  }

  // turbo:before-stream-render, on the document: Turbo awaits detail.render, so wrapping it runs after the morph.
  wrapRender(event) {
    if (!this.cellId || event.target.getAttribute("target") !== this.cellId) return

    const render = event.detail.render
    event.detail.render = async (streamElement) => {
      await render(streamElement)
      this.restoreFocus()
    }
  }

  restoreFocus() {
    const button = document.getElementById(this.buttonId)
    const cell = document.getElementById(this.cellId)
    this.buttonId = this.cellId = null

    if (button) {
      button.focus()
    } else if (cell) {
      cell.setAttribute("tabindex", "-1") // focusable from script only, not a Tab stop
      cell.focus()
    }
  }
}
