// 拖曳排序。滑鼠、觸控、手寫筆共用 pointer 事件；鍵盤操作由各清單自己的上下移按鈕負責
export function sortable(list, { item, handle, onChange }) {
  list.addEventListener("pointerdown", (event) => {
    const grip = event.target.closest(handle || item)
    const dragged = event.target.closest(item)
    if (!grip || !dragged || dragged.parentElement !== list || event.button !== 0) return
    if (!handle && event.target.closest("button, a, input, select, textarea")) return

    event.preventDefault()
    const pointer = event.pointerId
    let moved = false
    dragged.classList.add("is-dragging")

    const move = (step) => {
      if (step.pointerId !== pointer) return
      const target = document.elementFromPoint(step.clientX, step.clientY)?.closest(item)
      if (!target || target === dragged || target.parentElement !== list) return

      const box = target.getBoundingClientRect()
      const sideways = list.children.length > 1 && Math.abs(list.children[0].getBoundingClientRect().top - list.children[1].getBoundingClientRect().top) < 5
      const after = sideways ? step.clientX > box.left + box.width / 2 : step.clientY > box.top + box.height / 2
      const place = after ? target.nextSibling : target
      if (place !== dragged && place !== dragged.nextSibling) { list.insertBefore(dragged, place); moved = true }
    }
    const finish = (step) => {
      if (step.pointerId !== pointer) return
      document.removeEventListener("pointermove", move)
      document.removeEventListener("pointerup", finish)
      document.removeEventListener("pointercancel", finish)
      dragged.classList.remove("is-dragging")
      if (moved) onChange?.()
    }
    document.addEventListener("pointermove", move)
    document.addEventListener("pointerup", finish)
    document.addEventListener("pointercancel", finish)
  })
}

// 把元素往前或往後移一格
export function shift(node, step) {
  const other = step < 0 ? node.previousElementSibling : node.nextElementSibling
  if (!other) return false

  step < 0 ? other.before(node) : other.after(node)
  return true
}
