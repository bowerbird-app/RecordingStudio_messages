import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["references", "chipTemplate", "files", "imageTemplate", "fileInput"]

  connect() {
    this.previewUrls = []
    this.sending = false
    this.onInsert = this.onInsert.bind(this)
    this.onChipRemoved = this.onChipRemoved.bind(this)
    window.addEventListener("messages:composer-insert", this.onInsert)
    this.element.addEventListener("chip:removed", this.onChipRemoved)
  }

  disconnect() {
    window.removeEventListener("messages:composer-insert", this.onInsert)
    this.element.removeEventListener("chip:removed", this.onChipRemoved)
    this.revokePreviews()
  }

  onInsert(event) {
    const detail = event.detail || {}
    if (detail.reference) {
      this.addReference(detail.reference)
    } else if (detail.text) {
      this.appendText(detail.text)
    }
    this.closeOpenActionModal()
  }

  closeOpenActionModal() {
    document.querySelectorAll("[id^='messages-composer-action-']").forEach((modal) => {
      if (!modal.matches("[data-controller~='flat-pack--modal']")) return
      if (modal.classList.contains("hidden")) return

      modal.querySelector("[data-action='flat-pack--modal#close']")?.click()
    })
  }

  appendText(text) {
    const field = this.bodyField()
    if (!field) return

    const chunk = text.toString()
    field.value = field.value ? `${field.value.replace(/\s+$/, "")}\n\n${chunk}` : chunk
    field.dispatchEvent(new Event("input", { bubbles: true }))
  }

  addReference(reference) {
    if (!this.hasReferencesTarget) return
    if (!reference.recording_id) return
    if (this.existingIds().includes(String(reference.recording_id))) return

    const index = `${Date.now()}${this.referencesTarget.children.length}`
    const wrap = document.createElement("div")
    wrap.dataset.pendingReference = "true"
    wrap.className = "inline-flex"
    wrap.append(this.hiddenInput(index, "recording_id", reference.recording_id))
    if (reference.title) wrap.append(this.hiddenInput(index, "title", reference.title))
    if (reference.url) wrap.append(this.hiddenInput(index, "url", reference.url))
    wrap.append(this.chipFor(reference.title))
    this.referencesTarget.append(wrap)
  }

  chipFor(title) {
    if (!this.hasChipTemplateTarget) return document.createTextNode(title || "")

    const html = this.chipTemplateTarget.innerHTML.replaceAll("__TITLE__", this.escapeHtml(title || ""))
    const wrap = document.createElement("template")
    wrap.innerHTML = html
    return wrap.content
  }

  filesChanged() {
    this.renderPendingFiles()
  }

  removePendingFile(event) {
    event.preventDefault()
    const row = event.currentTarget.closest("[data-pending-file]")
    this.dropFile(Number(row?.dataset.fileIndex))
  }

  // A second Enter while the first post is in flight still reaches the server.
  // The frame aborts the first fetch, and it does not stop the write.
  guardSubmit(event) {
    if (this.sending) {
      event.preventDefault()
      return
    }

    this.sending = true
  }

  submitEnded(event) {
    this.sending = false
    if (!event.detail?.success) return
    if (!this.successfulStream(event)) return

    this.clearPendingFiles()
    this.clearBody()
  }

  onChipRemoved(event) {
    const reference = event.target.closest("[data-pending-reference]")
    if (reference) {
      reference.remove()
      return
    }

    const file = event.target.closest("[data-pending-file]")
    if (!file) return

    this.dropFile(Number(file.dataset.fileIndex))
  }

  renderPendingFiles() {
    if (!this.hasFilesTarget) return

    this.revokePreviews()
    this.filesTarget.replaceChildren()
    Array.from(this.fileInputTarget.files || []).forEach((file, index) => {
      this.filesTarget.append(this.previewFor(file, index))
    })
  }

  previewFor(file, index) {
    if (file.type.startsWith("image/") && this.hasImageTemplateTarget) {
      const url = URL.createObjectURL(file)
      this.previewUrls.push(url)
      return this.fillTemplate(this.imageTemplateTarget, {
        __NAME__: file.name,
        __URL__: url,
        __INDEX__: String(index)
      })
    }

    const wrap = document.createElement("div")
    wrap.dataset.pendingFile = "true"
    wrap.dataset.fileIndex = String(index)
    wrap.className = "inline-flex"
    wrap.append(this.chipFor(file.name))
    return wrap
  }

  dropFile(index) {
    if (!this.hasFileInputTarget || Number.isNaN(index)) return

    const transfer = new DataTransfer()
    Array.from(this.fileInputTarget.files).forEach((file, fileIndex) => {
      if (fileIndex !== index) transfer.items.add(file)
    })
    this.fileInputTarget.files = transfer.files
    this.renderPendingFiles()
  }

  clearPendingFiles() {
    this.revokePreviews()
    if (this.hasFilesTarget) this.filesTarget.replaceChildren()
    if (this.hasFileInputTarget) this.fileInputTarget.value = ""
  }

  revokePreviews() {
    ;(this.previewUrls || []).forEach((url) => URL.revokeObjectURL(url))
    this.previewUrls = []
  }

  fillTemplate(template, replacements) {
    let html = template.innerHTML
    Object.entries(replacements).forEach(([key, value]) => {
      html = html.replaceAll(key, this.escapeHtml(value))
    })
    const wrap = document.createElement("template")
    wrap.innerHTML = html
    return wrap.content
  }

  escapeHtml(value) {
    return String(value).replace(/[&<>"']/g, (character) => ({
      "&": "&amp;",
      "<": "&lt;",
      ">": "&gt;",
      "\"": "&quot;",
      "'": "&#39;"
    }[character]))
  }

  existingIds() {
    return Array.from(
      this.referencesTarget.querySelectorAll('input[name*="[recording_id]"]')
    ).map((input) => input.value)
  }

  hiddenInput(index, field, value) {
    const input = document.createElement("input")
    input.type = "hidden"
    input.name = `message[references][${index}][${field}]`
    input.value = value
    return input
  }

  bodyField() {
    return this.element.querySelector('textarea[name="message[body]"]')
  }

  clearBody() {
    const field = this.bodyField()
    if (!field || field.value === "") return

    field.value = ""
    field.dispatchEvent(new Event("input", { bubbles: true }))
  }

  // A rejected HTML send follows a redirect and reports success. Only a
  // turbo-stream success means the message was stored and the draft can go.
  successfulStream(event) {
    const type = event.detail.fetchResponse?.contentType || ""
    return type.includes("text/vnd.turbo-stream.html")
  }
}
