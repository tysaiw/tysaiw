// 放進購物車時留在原頁，跳出小視窗。失敗時退回一般表單送出
document.addEventListener("submit", async (event) => {
  const form = event.target.closest("[data-cart-form]")
  const dialog = document.querySelector("[data-cart-dialog]")
  if (!form || !dialog?.showModal) return

  event.preventDefault()
  const button = form.querySelector("[type=submit], button:not([type=button])")
  button.disabled = true
  try {
    const response = await fetch(form.action, { method: "POST", body: new FormData(form), headers: { Accept: "application/json", "X-Requested-With": "XMLHttpRequest" } })
    const result = await response.json()
    dialog.querySelector("[data-cart-message]").textContent = result.message || result.error
    dialog.querySelector("[data-cart-line]").textContent = result.ok ? `${result.title}，${result.added} 件，${result.total}` : ""
    dialog.showModal()
    if (result.ok) {
      document.querySelectorAll("[data-cart-count]").forEach((badge) => { badge.textContent = result.count; badge.hidden = false })
      document.dispatchEvent(new CustomEvent("shop:added", { detail: result }))
    }
  } catch {
    form.submit()
  } finally {
    button.disabled = false
  }
})

document.addEventListener("click", (event) => {
  if (event.target.matches("[data-cart-dialog]")) event.target.close()
})
