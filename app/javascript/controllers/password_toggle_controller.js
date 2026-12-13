import { Controller } from "@hotwired/stimulus"

// M10: shows or hides the password in one field (app/views/shared/_password_field.html.slim).
//
// The button is a toggle button: its label stays "Show password" and aria-pressed says whether the password is shown
// (advisor, 2026-12-13: a label that changes as well as aria-pressed makes a screen reader say a confusing sentence).
// Only the icon changes, for sighted users, and CSS changes it from aria-pressed (an <svg> has no `hidden`
// property, so JavaScript cannot hide it that way).
//
// The button starts with the hidden attribute and is shown here, so without JavaScript there is no button that does
// nothing. The field goes back to type="password" before the form is sent (a password manager looks for that type),
// before Turbo keeps a copy of the page in its cache, and when the field leaves the page.
export default class extends Controller {
  static targets = ["input", "button"]

  connect() {
    this.hide = this.hide.bind(this)
    this.form = this.inputTarget.form
    this.form?.addEventListener("submit", this.hide)
    document.addEventListener("turbo:before-cache", this.hide)
    this.buttonTarget.hidden = false
  }

  disconnect() {
    this.form?.removeEventListener("submit", this.hide)
    document.removeEventListener("turbo:before-cache", this.hide)
    this.hide()
  }

  toggle() {
    this.show(this.inputTarget.type === "password")
  }

  hide() {
    this.show(false)
  }

  // pointerdown on the button (mouse or touch). Stopping its default keeps the focus in the field, so the user types
  // on where they were. With the keyboard (Tab to the button, then Space or Enter) there is no pointerdown: the focus
  // stays on the button, where a screen reader reads the new aria-pressed.
  keepFocus(event) {
    if (document.activeElement === this.inputTarget) event.preventDefault()
  }

  show(shown) {
    const input = this.inputTarget
    if ((input.type === "text") === shown) return

    // Changing the type can move the caret to the end (Chrome, Safari): put it back where it was.
    const focused = document.activeElement === input
    const { selectionStart, selectionEnd, selectionDirection } = input
    input.type = shown ? "text" : "password"
    if (focused && selectionStart !== null) input.setSelectionRange(selectionStart, selectionEnd, selectionDirection)

    this.buttonTarget.setAttribute("aria-pressed", String(shown))
  }
}
