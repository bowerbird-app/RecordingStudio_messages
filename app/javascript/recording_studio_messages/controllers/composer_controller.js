import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["references", "chipTemplate", "files", "imageTemplate", "fileInput", "pendingTemplate", "token"]
  static values = { listId: String }

  connect() {
    this.previewUrls = []
    this.queue = []
    this.inflight = null
    this.releasing = false
    this.onInsert = this.onInsert.bind(this)
    this.onChipRemoved = this.onChipRemoved.bind(this)
    this.prepareSubmit = this.prepareSubmit.bind(this)
    this.onRequestError = this.onRequestError.bind(this)
    window.addEventListener("messages:composer-insert", this.onInsert)
    this.element.addEventListener("chip:removed", this.onChipRemoved)
    this.element.addEventListener("submit", this.prepareSubmit, true)
    document.addEventListener("turbo:fetch-request-error", this.onRequestError)
  }

  disconnect() {
    window.removeEventListener("messages:composer-insert", this.onInsert)
    this.element.removeEventListener("chip:removed", this.onChipRemoved)
    this.element.removeEventListener("submit", this.prepareSubmit, true)
    document.removeEventListener("turbo:fetch-request-error", this.onRequestError)
    this.revokePreviews()
    this.queue.concat(this.inflight || []).forEach((item) => this.revokeItem(item))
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

  // Turbo reads the form during the submit event. Capture runs first so the
  // token is in that read, and a second submit on this form is queued instead
  // of aborted. The field stays until turbo:submit-start.
  prepareSubmit(event) {
    if (this.releasing) return

    if (!this.hasDraft()) {
      event.preventDefault()
      event.stopPropagation()
      return
    }

    if (this.inflight) {
      event.preventDefault()
      event.stopPropagation()
      if (this.inflight.cleared) this.enqueueDraft()
      return
    }

    this.inflight = this.captureSend()
    if (this.hasTokenTarget) this.tokenTarget.value = this.inflight.token
  }

  submitStarted() {
    const item = this.inflight
    if (!item) return

    if (!item.shown) this.showPending(item)
    const draft = item.preservedDraft
    this.clearComposer()
    item.shown = true
    item.cleared = true
    item.preservedDraft = null
    if (draft) this.applyDraft(draft)
  }

  submitEnded(event) {
    const success = Boolean(event.detail?.success) && this.successfulStream(event)
    this.finish(success)
  }

  submitFailed(event) {
    this.onRequestError(event)
  }

  onRequestError(event) {
    if (!this.inflight || this.inflight.handled) return

    const form = event.detail?.formSubmission?.formElement
    if (form) {
      if (form !== this.element) return
    } else if (event.target !== this.element) {
      return
    }

    this.finish(false)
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

  hasDraft() {
    const body = (this.bodyField()?.value || "").trim()
    const files = this.hasFileInputTarget && this.fileInputTarget.files?.length
    const references = this.hasReferencesTarget && this.referencesTarget.querySelector("input")
    return body.length > 0 || Boolean(files) || Boolean(references)
  }

  captureDraft() {
    return {
      body: this.bodyField()?.value || "",
      files: this.hasFileInputTarget ? Array.from(this.fileInputTarget.files || []) : [],
      references: this.referenceSnapshots()
    }
  }

  captureSend() {
    const draft = this.captureDraft()
    return {
      token: crypto.randomUUID(),
      body: draft.body,
      files: draft.files,
      references: draft.references,
      imageUrls: draft.files.filter((file) => file.type.startsWith("image/")).map((file) => ({
        name: file.name,
        url: URL.createObjectURL(file)
      })),
      shown: false,
      cleared: false,
      handled: false
    }
  }

  referenceSnapshots() {
    if (!this.hasReferencesTarget) return []

    return Array.from(this.referencesTarget.querySelectorAll("[data-pending-reference]")).map((row) => {
      const value = (field) => row.querySelector(`input[name*="[${field}]"]`)?.value || ""
      return {
        recording_id: value("recording_id"),
        title: value("title"),
        url: value("url")
      }
    }).filter((reference) => reference.recording_id)
  }

  enqueueDraft() {
    const item = this.captureSend()
    this.queue.push(item)
    this.showPending(item)
    this.clearComposer()
  }

  showPending(item) {
    if (!this.hasPendingTemplateTarget || item.shown) return

    const html = this.pendingTemplateTarget.innerHTML
      .replaceAll("__TOKEN__", this.escapeHtml(item.token))
      .replaceAll("__BODY__", this.escapeHtml(item.body))
    const wrap = document.createElement("template")
    wrap.innerHTML = html.trim()
    const node = wrap.content.querySelector("[data-pending-message]") || wrap.content.firstElementChild
    if (!node) return

    node.querySelector("[data-pending-status]")
      ?.setAttribute("data-flat-pack-chat-group-status", "true")

    const images = node.querySelector("[data-pending-images]")
    if (images && item.imageUrls.length === 0) {
      images.parentElement?.remove()
    } else {
      item.imageUrls.forEach((image) => {
        const frame = document.createElement("div")
        frame.className = "max-w-sm w-full overflow-hidden rounded-[var(--radius-lg)] border border-[var(--chat-attachment-border-color)]"
        const img = document.createElement("img")
        img.src = image.url
        img.alt = image.name
        img.className = "h-full w-full object-cover"
        frame.append(img)
        images?.append(frame)
      })
    }

    const list = this.messagesElement()
    if (!list) return

    document.getElementById(this.listIdValue.replace(/-messages$/, "-empty"))?.remove()
    list.append(node)
    item.shown = true
    list.scrollTop = list.scrollHeight
  }

  messagesElement() {
    const list = document.getElementById(this.listIdValue)
    if (!list) return null

    return list.querySelector("[data-flat-pack--chat-scroll-target='messages']") || list
  }

  clearComposer() {
    const field = this.bodyField()
    if (field && field.value !== "") {
      field.value = ""
      field.dispatchEvent(new Event("input", { bubbles: true }))
    } else if (field) {
      field.value = ""
    }
    if (this.hasTokenTarget) this.tokenTarget.value = ""
    this.clearPendingFiles()
    if (this.hasReferencesTarget) this.referencesTarget.replaceChildren()
  }

  applyDraft(draft) {
    const field = this.bodyField()
    if (field) {
      field.value = draft.body
      field.dispatchEvent(new Event("input", { bubbles: true }))
    }
    this.applyFiles(draft.files)
    this.applyReferences(draft.references)
  }

  applySend(item) {
    const field = this.bodyField()
    if (field) field.value = item.body
    if (this.hasTokenTarget) this.tokenTarget.value = item.token
    this.applyFiles(item.files)
    this.applyReferences(item.references)
  }

  applyFiles(files) {
    if (!this.hasFileInputTarget) return

    const transfer = new DataTransfer()
    ;(files || []).forEach((file) => transfer.items.add(file))
    this.fileInputTarget.files = transfer.files
    this.renderPendingFiles()
  }

  applyReferences(references) {
    if (!this.hasReferencesTarget) return

    this.referencesTarget.replaceChildren()
    ;(references || []).forEach((reference) => this.addReference(reference))
  }

  finish(success) {
    const item = this.inflight
    if (!item || item.handled) return

    item.handled = true
    if (success) {
      this.revokeItem(item)
      this.inflight = null
      this.pump()
      return
    }

    const dropped = [item, ...this.queue]
    this.queue = []
    this.inflight = null
    dropped.forEach((entry) => {
      document.getElementById(`pending-${entry.token}`)?.remove()
      this.revokeItem(entry)
    })
    this.restoreDropped(dropped)
  }

  pump() {
    if (this.inflight || this.queue.length === 0) return

    const next = this.queue.shift()
    next.preservedDraft = this.captureDraft()
    next.handled = false
    this.inflight = next
    this.applySend(next)
    this.releasing = true
    this.element.requestSubmit()
    this.releasing = false
  }

  restoreDropped(items) {
    const current = this.captureDraft()
    const texts = items.map((item) => item.body).filter((body) => body.length > 0)
    if (current.body.length > 0) texts.push(current.body)

    const field = this.bodyField()
    if (field) {
      field.value = texts.join("\n\n")
      field.dispatchEvent(new Event("input", { bubbles: true }))
    }

    this.applyFiles(items.flatMap((item) => item.files).concat(current.files))
    this.applyReferences(items.flatMap((item) => item.references).concat(current.references))
  }

  revokeItem(item) {
    ;(item.imageUrls || []).forEach((image) => URL.revokeObjectURL(image.url))
    item.imageUrls = []
  }

  // A rejected HTML send follows a redirect and reports success. Only a
  // turbo-stream success means the message was stored and the pending bubble
  // can stay for the stream to replace.
  successfulStream(event) {
    const type = event.detail.fetchResponse?.contentType || ""
    return type.includes("text/vnd.turbo-stream.html")
  }
}
