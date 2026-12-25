// 圖庫視窗。pickMedia() 回傳選到的圖片陣列，取消則是空陣列
import { el, request, iconButton } from "admin/dialogs"

const ENDPOINT = "/admin/media.json"

export async function uploadFiles(files, onError = () => {}) {
  const uploaded = []
  for (const file of files) {
    const body = new FormData()
    body.append("file", file)
    try { uploaded.push(await request(ENDPOINT, { method: "POST", body })) } catch (error) { onError(`${file.name}：${error.message}`) }
  }
  return uploaded
}

export function pickMedia({ multiple = false, title = "選圖片" } = {}) {
  return new Promise((resolve) => {
    const chosen = new Map()
    let page = 1, more = true, loading = false, term = ""
    const grid = el("div", { class: "media-grid" })
    const problem = el("p", { class: "danger-text", role: "alert", hidden: true })
    const accept = el("button", { type: "button", class: "button", disabled: true, onclick: () => finish([ ...chosen.values() ]) }, "用這張")
    const file = el("input", { type: "file", accept: "image/jpeg,image/png,image/webp,image/gif", multiple: true, class: "sr-only", onchange: () => upload(file.files) })
    const search = el("input", { type: "search", placeholder: "找檔名或替代文字", "aria-label": "找圖片", oninput: () => { clearTimeout(search.timer); search.timer = setTimeout(() => { term = search.value; reload() }, 250) } })
    const older = el("button", { type: "button", class: "button button--plain", onclick: () => load() }, "載入更多")
    const body = el("div", { class: "dialog__body stack" }, problem, grid, el("div", { class: "actions" }, older))
    const dialog = el("dialog", { class: "dialog--wide", "aria-label": title },
      el("div", { class: "dialog__head" }, el("h2", {}, title), el("div", { class: "actions" }, search, el("label", { class: "button button--plain" }, "上傳", file), iconButton("close", "關閉", () => finish([])))),
      body, el("div", { class: "dialog__foot" }, el("span", { class: "muted" }, "可以把檔案直接拖進來。上傳後會移除拍攝地點等資訊。"), accept))

    const finish = (result) => { dialog.close(); dialog.remove(); resolve(result) }
    const say = (message) => { problem.textContent = message; problem.hidden = !message }

    const tile = (asset) => {
      const button = el("button", { type: "button", class: "media-tile__image", "aria-pressed": "false", "aria-label": asset.alt || asset.filename, onclick: () => toggle(asset, button), ondblclick: () => finish([ asset ]) }, el("img", { src: asset.thumb, alt: "", loading: "lazy" }))
      return el("div", { class: "media-tile" }, button, el("small", {}, asset.filename))
    }
    const toggle = (asset, button) => {
      if (chosen.has(asset.id)) { chosen.delete(asset.id); button.setAttribute("aria-pressed", "false") } else {
        if (!multiple) { chosen.clear(); grid.querySelectorAll("[aria-pressed=true]").forEach((other) => other.setAttribute("aria-pressed", "false")) }
        chosen.set(asset.id, asset)
        button.setAttribute("aria-pressed", "true")
      }
      accept.disabled = chosen.size === 0
      accept.textContent = chosen.size > 1 ? `用這 ${chosen.size} 張` : "用這張"
    }
    const load = async () => {
      if (loading || !more) return
      loading = true
      try {
        const result = await request(`${ENDPOINT}?page=${page}&q=${encodeURIComponent(term)}`)
        grid.append(...result.assets.map(tile))
        more = result.more
        page += 1
        older.hidden = !more
        if (!grid.children.length) say(term ? "找不到符合的圖片" : "還沒有圖片，先上傳一張")
      } catch (error) { say(error.message) } finally { loading = false }
    }
    const reload = () => { page = 1; more = true; grid.replaceChildren(); say(""); load() }
    const upload = async (files) => {
      say("")
      const uploaded = await uploadFiles(files, say)
      uploaded.forEach((asset) => { const node = tile(asset); grid.prepend(node); toggle(asset, node.querySelector("button")) })
      file.value = ""
    }

    dialog.addEventListener("dragover", (event) => event.preventDefault())
    dialog.addEventListener("drop", (event) => { event.preventDefault(); upload(event.dataTransfer.files) })
    dialog.addEventListener("cancel", (event) => { event.preventDefault(); finish([]) })
    document.body.append(dialog)
    dialog.showModal()
    load()
  })
}

// 商品或系列的挑選視窗。kind 是 products 或 collections
export function pickRecord(kind, { multiple = false, title } = {}) {
  return new Promise((resolve) => {
    const chosen = new Map()
    const list = el("ul", { class: "todo" })
    const accept = el("button", { type: "button", class: "button", disabled: true, onclick: () => finish([ ...chosen.values() ]) }, "加入")
    const search = el("input", { type: "search", placeholder: "輸入名稱", "aria-label": "搜尋", oninput: () => { clearTimeout(search.timer); search.timer = setTimeout(load, 200) } })
    const dialog = el("dialog", { class: "dialog--wide", "aria-label": title },
      el("div", { class: "dialog__head" }, el("h2", {}, title), iconButton("close", "關閉", () => finish([]))),
      el("div", { class: "dialog__body stack" }, search, list), el("div", { class: "dialog__foot" }, el("span"), multiple ? accept : ""))
    const finish = (result) => { dialog.close(); dialog.remove(); resolve(result) }
    const load = async () => {
      const result = await request(`/admin/pickers/${kind}?q=${encodeURIComponent(search.value)}`).catch(() => ({ records: [] }))
      list.replaceChildren(...result.records.map((record) => {
        const picture = el("span", { class: "thumb" }, record.thumb ? el("img", { src: record.thumb, alt: "" }) : "")
        const text = el("span", {}, record.title, el("small", { class: "muted" }, record.note ? `　${record.note}` : ""))
        if (!multiple) return el("li", {}, picture, el("button", { type: "button", class: "link-button", onclick: () => finish([ record ]) }, record.title), el("small", { class: "muted" }, record.note || ""))
        const box = el("input", { type: "checkbox", checked: chosen.has(record.id), onchange: () => { box.checked ? chosen.set(record.id, record) : chosen.delete(record.id); accept.disabled = !chosen.size; accept.textContent = chosen.size ? `加入 ${chosen.size} 件` : "加入" } })
        return el("li", {}, el("label", { class: "cell-title" }, box, picture, text))
      }))
      if (!result.records.length) list.replaceChildren(el("li", {}, "找不到符合的項目"))
    }
    dialog.addEventListener("cancel", (event) => { event.preventDefault(); finish([]) })
    document.body.append(dialog)
    dialog.showModal()
    load()
  })
}
