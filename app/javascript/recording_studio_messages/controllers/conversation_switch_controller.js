import { Controller } from "@hotwired/stimulus"

const PANEL_ID = "messages-message-center-panel"
const ACTIVE_CLASS_FALLBACK = "rounded-[var(--radius-sm)] bg-[var(--list-item-active-background-color)]"

export default class extends Controller {
  connect() {
    this.onClick = this.onClick.bind(this)
    this.onFrameLoad = this.onFrameLoad.bind(this)
    this.onFrameMissing = this.onFrameMissing.bind(this)
    this.onRequestError = this.onRequestError.bind(this)
    this.onBeforeStreamRender = this.onBeforeStreamRender.bind(this)

    this.element.addEventListener("click", this.onClick)
    document.addEventListener("turbo:frame-load", this.onFrameLoad)
    document.addEventListener("turbo:frame-missing", this.onFrameMissing)
    document.addEventListener("turbo:fetch-request-error", this.onRequestError)
    document.addEventListener("turbo:before-stream-render", this.onBeforeStreamRender)
  }

  disconnect() {
    this.element.removeEventListener("click", this.onClick)
    document.removeEventListener("turbo:frame-load", this.onFrameLoad)
    document.removeEventListener("turbo:frame-missing", this.onFrameMissing)
    document.removeEventListener("turbo:fetch-request-error", this.onRequestError)
    document.removeEventListener("turbo:before-stream-render", this.onBeforeStreamRender)
    this.clearLoading()
  }

  onClick(event) {
    if (event.defaultPrevented || event.button !== 0) return
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return

    const target = event.target instanceof Element ? event.target : event.target?.parentElement
    const link = target?.closest("a.flat-pack-list-item-link")
    if (!link || !this.element.contains(link)) return
    if (link.target === "_blank" || link.dataset.turbo === "false") return

    this.activate(link)
    this.markLoading()
  }

  activate(link) {
    const item = link.closest("li[role='listitem']")
    if (!item || !this.element.contains(item)) return

    const activeClasses = this.activeClasses(link)
    this.element.querySelectorAll("li[role='listitem']").forEach((row) => {
      row.classList.remove(...activeClasses)
    })
    this.element.querySelectorAll("a.flat-pack-list-item-link").forEach((rowLink) => {
      rowLink.removeAttribute("aria-current")
    })

    item.classList.add(...activeClasses)
    link.setAttribute("aria-current", "page")
  }

  activeClasses(link) {
    const list = link.closest("[data-flat-pack--list-selectable-active-class-value]")
    const value = list?.getAttribute("data-flat-pack--list-selectable-active-class-value") || ACTIVE_CLASS_FALLBACK
    return value.split(" ").filter(Boolean)
  }

  onFrameLoad(event) {
    if (event.target?.id !== PANEL_ID) return

    this.clearLoading()
  }

  onFrameMissing(event) {
    if (event.target?.id !== PANEL_ID) return

    this.clearLoading()
  }

  onRequestError() {
    this.clearLoading()
  }

  onBeforeStreamRender(event) {
    const stream = event.target
    if (stream?.getAttribute?.("target") !== PANEL_ID) return

    const render = event.detail.render
    event.detail.render = async (streamElement) => {
      await render(streamElement)
      this.clearLoading()
    }
  }

  markLoading() {
    this.panel()?.setAttribute("aria-busy", "true")
  }

  clearLoading() {
    this.panel()?.removeAttribute("aria-busy")
  }

  panel() {
    return document.getElementById(PANEL_ID)
  }
}
