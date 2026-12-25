// 用頁面上的 <dialog> 取代瀏覽器內建的 confirm，回傳 Promise<boolean>
export function confirmDialog(message) {
  const dialog = document.getElementById("confirm-dialog")
  if (!dialog) return Promise.resolve(window.confirm(message))

  dialog.querySelector("#confirm-message").textContent = message
  dialog.returnValue = "no"
  dialog.showModal()
  return new Promise((resolve) => dialog.addEventListener("close", () => resolve(dialog.returnValue === "yes"), { once: true }))
}

export const csrfToken = () => document.querySelector("meta[name=csrf-token]")?.content || ""

// 帶 CSRF 的 JSON 請求。失敗時丟出伺服器給的說明
export async function request(url, { method = "GET", body, signal } = {}) {
  const form = body instanceof FormData
  const headers = { Accept: "application/json", "X-CSRF-Token": csrfToken(), "X-Requested-With": "XMLHttpRequest" }
  if (body && !form) headers["Content-Type"] = "application/json"
  const response = await fetch(url, { method, signal, headers, body: form ? body : body && JSON.stringify(body) })
  const data = response.headers.get("Content-Type")?.includes("json") ? await response.json() : null
  if (!response.ok) throw Object.assign(new Error(data?.error || (response.status === 401 ? "登入已經過期，請重新整理頁面再登入" : "沒有成功，請再試一次")), { status: response.status, data })
  return data
}

// 建立元素：el("button", { type: "button", class: "x", onclick: fn }, "文字")。文字一律當純文字，不會被當成 HTML
export function el(name, attributes = {}, ...children) {
  const node = document.createElement(name)
  for (const [key, value] of Object.entries(attributes)) {
    if (value === undefined || value === null || value === false) continue
    if (key.startsWith("on")) node.addEventListener(key.slice(2), value)
    else if (key === "value" || key === "checked" || key === "disabled" || key === "selected") node[key] = value
    else node.setAttribute(key, value === true ? "" : value)
  }
  node.append(...children.flat().filter((child) => child !== null && child !== undefined && child !== false))
  return node
}

const ICONS = {
  up: "M12 19V5M6 11l6-6 6 6", down: "M12 5v14M6 13l6 6 6-6", close: "M6 6l12 12M18 6L6 18", eye: "M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12zM12 15a3 3 0 100-6 3 3 0 000 6z",
  hidden: "M3 3l18 18M10 5.3A10 10 0 0112 5c6 0 10 7 10 7a17 17 0 01-3.2 3.9M6.5 6.7C3.7 8.5 2 12 2 12s4 7 10 7c1.7 0 3.200-.5 4.500-1.2", copy: "M9 9h11v11H9zM5 15H4V4h11v1", trash: "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13",
  left: "M19 12H5M11 6l-6 6 6 6", right: "M5 12h14M13 6l6 6-6 6", undo: "M9 7L4 12l5 5M4 12h10a6 6 0 016 6", redo: "M15 7l5 5-5 5M20 12H10a6 6 0 00-6 6", desktop: "M3 4h18v12H3zM8 20h8M12 16v4", mobile: "M7 2h10v20H7zM11 18h2", plus: "M12 5v14M5 12h14"
}

export function icon(name) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg")
  svg.setAttribute("viewBox", "0 0 24 24")
  svg.setAttribute("aria-hidden", "true")
  const path = document.createElementNS("http://www.w3.org/2000/svg", "path")
  path.setAttribute("d", ICONS[name])
  svg.append(path)
  return svg
}

export const iconButton = (name, label, onclick, attributes = {}) => el("button", { type: "button", class: "icon-button", "aria-label": label, title: label, onclick, ...attributes }, icon(name))
