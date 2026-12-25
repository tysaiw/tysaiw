// 手機選單，以及點別處就收起桌面的下拉選單
document.addEventListener("click", (event) => {
  if (event.target.closest("[data-menu-open]")) document.querySelector("[data-menu]")?.showModal()
  if (event.target.matches("[data-menu]")) event.target.close()

  document.querySelectorAll(".site-nav__group[open]").forEach((group) => { if (!group.contains(event.target)) group.open = false })
})
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") document.querySelectorAll(".site-nav__group[open]").forEach((group) => { group.open = false })
})
