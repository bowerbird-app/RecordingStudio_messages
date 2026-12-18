import { Controller } from "@hotwired/stimulus"

const PANEL_ID = "messages-message-center-panel"
const SIDEBAR_SELECTOR = '[data-flat-pack--chat-layout-target="sidebar"]'
const LINK_SELECTOR = "a.flat-pack-list-item-link"
const LOADING_SELECTOR = ".messages-panel-loading"
const DIM_CLASS = "opacity-45"
const SPINNER_CLASS = "flex"

export default class extends Controller {
  static values = {
    activeClass: String
  }

  connect() {
    this.switchId = 0
    this.latestSwitchId = 0
    this.pendingSwitchId = null
    this.pendingUrl = null
    this.inflightSwitchId = null
    this.switchIdByUrl = new Map()
    this.streamSwitchIds = []
    this.onClick = this.onClick.bind(this)
    this.onFrameLoad = this.onFrameLoad.bind(this)
    this.onFrameMissing = this.onFrameMissing.bind(this)
    this.onRequestError = this.onRequestError.bind(this)
    this.onBeforeFetchRequest = this.onBeforeFetchRequest.bind(this)
    this.onBeforeFetchResponse = this.onBeforeFetchResponse.bind(this)
    this.onBeforeStreamRender = this.onBeforeStreamRender.bind(this)
    this.onBeforeCache = this.onBeforeCache.bind(this)
    this.element.addEventListener("click", this.onClick)
    document.addEventListener("turbo:frame-load", this.onFrameLoad)
    document.addEventListener("turbo:frame-missing", this.onFrameMissing)
    document.addEventListener("turbo:fetch-request-error", this.onRequestError)
    document.addEventListener("turbo:before-fetch-request", this.onBeforeFetchRequest)
    document.addEventListener("turbo:before-fetch-response", this.onBeforeFetchResponse)
    document.addEventListener("turbo:before-stream-render", this.onBeforeStreamRender)
    document.addEventListener("turbo:before-cache", this.onBeforeCache)
  }

  disconnect() {
    this.element.removeEventListener("click", this.onClick)
    document.removeEventListener("turbo:frame-load", this.onFrameLoad)
    document.removeEventListener("turbo:frame-missing", this.onFrameMissing)
    document.removeEventListener("turbo:fetch-request-error", this.onRequestError)
    document.removeEventListener("turbo:before-fetch-request", this.onBeforeFetchRequest)
    document.removeEventListener("turbo:before-fetch-response", this.onBeforeFetchResponse)
    document.removeEventListener("turbo:before-stream-render", this.onBeforeStreamRender)
    document.removeEventListener("turbo:before-cache", this.onBeforeCache)
    this.clearLoading()
  }

  onClick(event) {
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return

    const link = event.target.closest?.(LINK_SELECTOR)
    if (!link || !this.element.contains(link)) return
    if (link.target === "_blank" || link.hasAttribute("download")) return

    const sidebar = link.closest(SIDEBAR_SELECTOR)
    if (!sidebar || !this.element.contains(sidebar)) return
    if (!this.targetsPanel(link)) return

    this.switchId += 1
    this.latestSwitchId = this.switchId
    this.pendingSwitchId = this.switchId
    this.pendingUrl = this.absoluteUrl(link.getAttribute("href"))
    this.switchIdByUrl.set(this.pendingUrl, this.pendingSwitchId)
    this.activate(link, sidebar)
    this.markLoading()
  }

  targetsPanel(link) {
    if (link.getAttribute("data-turbo-frame") === PANEL_ID) return true

    const href = link.getAttribute("href") || ""
    const hash = href.includes("#") ? href.slice(href.indexOf("#") + 1) : ""
    if (hash === PANEL_ID) return true

    return link.getAttribute("data-turbo-stream") === "true"
  }

  activate(link, sidebar) {
    const activeClasses = this.activeClasses(sidebar)
    sidebar.querySelectorAll("li[role='listitem']").forEach((item) => {
      item.classList.remove(...activeClasses)
    })
    sidebar.querySelectorAll(LINK_SELECTOR).forEach((item) => {
      if (item.getAttribute("aria-current") === "page") item.removeAttribute("aria-current")
    })

    link.closest("li[role='listitem']")?.classList.add(...activeClasses)
    link.setAttribute("aria-current", "page")
  }

  activeClasses(sidebar) {
    const passed = (this.hasActiveClassValue ? this.activeClassValue : "").trim()
    const listed = sidebar.querySelector("[data-flat-pack--list-selectable-active-class-value]")
      ?.getAttribute("data-flat-pack--list-selectable-active-class-value") || ""
    return (passed || listed).split(/\s+/).filter(Boolean)
  }

  onFrameLoad(event) {
    if (event.target?.id !== PANEL_ID) return

    this.finishIfCurrent(this.frameUrl(event.target))
  }

  onFrameMissing(event) {
    if (event.target?.id !== PANEL_ID) return

    this.finishIfCurrent(this.frameUrl(event.target))
  }

  onRequestError(event) {
    const request = event.detail?.request
    const url = request?.url?.href || (typeof request?.url?.toString === "function" ? request.url.toString() : "")
    if (!url) return

    this.finishIfCurrent(url)
  }

  onBeforeFetchRequest(event) {
    const href = this.urlHref(event.detail?.url)
    const switchId = this.switchIdForUrl(href)
    if (switchId == null) return

    this.switchIdByUrl.set(this.absoluteUrl(href), switchId)
  }

  onBeforeFetchResponse(event) {
    const fetchResponse = event.detail?.fetchResponse
    const contentType = fetchResponse?.contentType || ""
    if (!contentType.includes("turbo-stream")) return

    const switchId = this.switchIdForUrl(fetchResponse?.response?.url)
    if (switchId == null) return

    this.streamSwitchIds.push(switchId)
  }

  onBeforeStreamRender(event) {
    const stream = event.target
    if (stream?.getAttribute?.("target") !== PANEL_ID) return

    const switchId = this.streamSwitchIds.shift() ?? null
    this.inflightSwitchId = switchId
    if (switchId != null && switchId < this.latestSwitchId) {
      event.preventDefault()
      return
    }

    const render = event.detail.render
    event.detail.render = async (streamElement) => {
      try {
        await render(streamElement)
      } finally {
        if (switchId != null && switchId === this.pendingSwitchId) this.clearLoading()
      }
    }
  }

  onBeforeCache() {
    this.clearLoading()
  }

  finishIfCurrent(url) {
    if (this.pendingSwitchId == null || !this.pendingUrl) return
    if (!this.sameUrl(url, this.pendingUrl)) return

    this.clearLoading()
  }

  markLoading() {
    const panel = this.panel()
    if (!panel) return

    panel.setAttribute("aria-busy", "true")
    panel.classList.add(DIM_CLASS)
    const loading = this.loadingOverlay(panel)
    loading?.classList.remove("hidden")
    loading?.classList.add(SPINNER_CLASS)
  }

  clearLoading() {
    const panel = this.panel()
    if (panel) {
      panel.removeAttribute("aria-busy")
      panel.classList.remove(DIM_CLASS)
      const loading = this.loadingOverlay(panel)
      loading?.classList.add("hidden")
      loading?.classList.remove(SPINNER_CLASS)
    }

    this.pendingUrl = null
    this.pendingSwitchId = null
    this.inflightSwitchId = null
    this.switchIdByUrl = new Map()
    this.streamSwitchIds = []
  }

  urlHref(url) {
    return url?.href || (typeof url?.toString === "function" ? url.toString() : "")
  }

  switchIdForUrl(url) {
    const href = this.urlHref(url) || url
    if (!href) return null

    for (const [known, switchId] of this.switchIdByUrl) {
      if (this.sameUrl(known, href)) return switchId
    }

    return null
  }

  panel() {
    return this.element.querySelector(`#${PANEL_ID}`) || document.getElementById(PANEL_ID)
  }

  loadingOverlay(panel) {
    return panel.parentElement?.querySelector(":scope > .messages-panel-loading") || panel.querySelector(LOADING_SELECTOR)
  }

  frameUrl(frame) {
    return frame.getAttribute("src") || frame.src || ""
  }

  absoluteUrl(href) {
    try {
      return new URL(href, window.location.href).href
    } catch (_error) {
      return href || ""
    }
  }

  sameUrl(left, right) {
    if (!left || !right) return false

    try {
      const current = new URL(left, window.location.href)
      const pending = new URL(right, window.location.href)
      return current.origin === pending.origin && current.pathname === pending.pathname && current.search === pending.search
    } catch (_error) {
      return false
    }
  }
}
