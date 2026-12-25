import { Controller } from "@hotwired/stimulus"

const SVG = "http://www.w3.org/2000/svg"
const FULL = new Intl.NumberFormat("zh-TW")
const SHORT = new Intl.NumberFormat("zh-TW", { notation: "compact", maximumFractionDigits: 1 })
const WEEKDAYS = [..."日一二三四五六"]
const MAX_BAR = 24

// 營收、花費、造訪與搜尋點擊共用同一條時間軸。
// 指到哪一天，每一列左邊的數字就換成那一天的，所以不需要浮動的提示框蓋住圖。
export default class extends Controller {
  static targets = ["source", "surface", "when", "value", "aside", "plot", "axis", "live"]

  connect() {
    const { dates, rows } = JSON.parse(this.sourceTarget.textContent)
    this.dates = dates.map((text) => { const [ year, month, day ] = text.split("-").map(Number); return new Date(year, month - 1, day) })
    this.rows = rows
    this.summary = { when: this.whenTarget.textContent, values: this.valueTargets.map((element) => [...element.childNodes]), asides: this.asideTargets.map((element) => [...element.childNodes]) }
    this.picked = null
    this.observer = new ResizeObserver(() => this.draw())
    this.observer.observe(this.surfaceTarget)
  }

  disconnect() {
    this.observer.disconnect()
    this.reset()
  }

  // ── 指到某一天 ─────────────────────────

  move(event) {
    const box = this.plotTargets[0].getBoundingClientRect()
    const offset = event.clientX - box.left
    if (offset < 0 || offset > box.width) return this.leave()

    this.pick(Math.min(this.dates.length - 1, Math.floor(offset / this.band)))
  }

  leave() {
    if (this.picked === null) return

    this.picked = null
    this.reset()
    this.mark()
  }

  step(event) {
    const last = this.dates.length - 1
    const next = { ArrowLeft: this.picked === null ? last : this.picked - 1, ArrowRight: this.picked === null ? last : this.picked + 1, Home: 0, End: last }[event.key]
    if (event.key === "Escape") return this.leave()
    if (next === undefined) return

    event.preventDefault()
    this.pick(Math.max(0, Math.min(last, next)))
    this.liveTarget.textContent = [this.whenTarget.textContent, ...this.rows.map((row, index) => `${this.titles[index]} ${this.valueTargets[index].textContent}`)].join("，")
  }

  pick(index) {
    if (index === this.picked) return

    this.picked = index
    this.whenTarget.textContent = this.dayLabel(this.dates[index])
    this.rows.forEach((row, position) => {
      this.valueTargets[position].replaceChildren(...(row.values[index] === null ? ["還沒有資料"] : this.amount(row, row.values[index])))
      this.asideTargets[position].replaceChildren(row.orders ? `${row.orders[index]} 張訂單` : "")
    })
    this.mark()
  }

  reset() {
    this.whenTarget.textContent = this.summary.when
    this.valueTargets.forEach((element, index) => element.replaceChildren(...this.summary.values[index]))
    this.asideTargets.forEach((element, index) => element.replaceChildren(...this.summary.asides[index]))
  }

  mark() {
    const x = this.picked === null ? 0 : this.center(this.picked)
    this.charts.forEach(({ svg, bars, guide, marker, points }) => {
      svg.classList.toggle("is-picking", this.picked !== null)
      bars.forEach((bar, index) => bar?.classList.toggle("is-picked", index === this.picked))
      set(guide, { x1: x, x2: x })
      const point = this.picked === null ? null : points[this.picked]
      if (marker) { marker.classList.toggle("is-shown", Boolean(point)); if (point) set(marker, { cx: point[0], cy: point[1] }) }
    })
  }

  // ── 畫圖 ─────────────────────────

  draw() {
    const width = this.plotTargets[0].clientWidth
    if (!width) return

    this.band = width / this.dates.length
    this.charts = this.rows.map((row, index) => this.chart(row, this.plotTargets[index], width))
    this.drawAxis(width)
    this.mark()
  }

  chart(row, plot, width) {
    const height = plot.clientHeight
    const ceiling = niceCeiling(Math.max(...row.values.map((value) => value ?? 0)))
    const top = 16
    const base = height - 1
    const y = (value) => base - (value / ceiling) * (base - top)
    const svg = make("svg", { width, height, viewBox: `0 0 ${width} ${height}`, "aria-hidden": "true", class: `plot plot--${row.key}` })

    const ticks = height > 90 ? [ceiling / 2, ceiling] : [ceiling]
    ticks.forEach((tick) => {
      const line = Math.round(y(tick)) + 0.5
      svg.append(make("line", { class: "plot__grid", x1: 0, x2: width, y1: line, y2: line }), make("text", { class: "plot__tick", x: width, y: line - 4, "text-anchor": "end" }, this.tick(row, tick)))
    })

    const points = row.values.map((value, index) => (value === null ? null : [this.center(index), y(value)]))
    const bars = []
    let marker = null
    if (row.kind === "columns") {
      row.values.forEach((value, index) => { bars.push(value ? svg.appendChild(make("path", { class: "plot__bar", d: this.column(index, Math.min(y(value), base - 1), base) })) : null) })
    } else {
      segments(points).forEach((segment) => {
        const line = segment.map(([px, py]) => `${px.toFixed(1)},${py.toFixed(1)}`).join(" L")
        svg.append(make("path", { class: "plot__area", d: `M${segment[0][0].toFixed(1)},${base} L${line} L${segment.at(-1)[0].toFixed(1)},${base} Z` }), make("path", { class: "plot__line", d: `M${line}` }))
      })
      marker = make("circle", { class: "plot__marker", r: 5 })
    }
    const guide = make("line", { class: "plot__guide", y1: 0, y2: height })
    svg.append(make("line", { class: "plot__base", x1: 0, x2: width, y1: base + 0.5, y2: base + 0.5 }), guide)
    if (marker) svg.append(marker)
    plot.replaceChildren(svg)
    return { svg, bars, guide, marker, points }
  }

  // 上緣圓角、貼著基準線的那邊是直角
  column(index, top, base) {
    const width = Math.min(MAX_BAR, Math.max(1.5, this.band - 2))
    const left = this.center(index) - width / 2
    const corner = Math.min(4, width / 2, base - top)
    return `M${left},${base} V${top + corner} Q${left},${top} ${left + corner},${top} H${left + width - corner} Q${left + width},${top} ${left + width},${top + corner} V${base} Z`
  }

  drawAxis(width) {
    const svg = make("svg", { width, height: 20, "aria-hidden": "true" })
    const last = this.dates.length - 1
    const every = [1, 2, 7, 14, 28].find((days) => days * this.band >= 72) ?? 28
    for (let index = last; index >= 0; index -= every) {
      const x = this.center(index)
      const anchor = x > width - 20 ? "end" : x < 20 ? "start" : "middle"
      svg.append(make("text", { class: "plot__tick", x: anchor === "end" ? width : anchor === "start" ? 0 : x, y: 14, "text-anchor": anchor }, `${this.dates[index].getMonth() + 1}/${this.dates[index].getDate()}`))
    }
    this.axisTarget.replaceChildren(svg)
  }

  center(index) { return this.band * (index + 0.5) }
  dayLabel(date) { return `${date.getMonth() + 1}/${date.getDate()}（${WEEKDAYS[date.getDay()]}）` }
  tick(row, value) { return `${row.unit === "count" ? "" : row.unit === "TWD" ? "NT$" : `${row.unit} `}${value >= 10000 ? SHORT.format(value) : FULL.format(value)}` }

  // 幣別縮小放前面，數字才夠大又不會撞到圖
  amount(row, value) {
    if (row.unit === "count") return [FULL.format(value)]

    const unit = document.createElement("small")
    unit.textContent = row.unit === "TWD" ? "NT$" : `${row.unit} `
    return [unit, FULL.format(value)]
  }

  get titles() { return this.valueTargets.map((element) => element.parentElement.querySelector("h3").textContent) }
}

function make(name, attributes, text) {
  const element = set(document.createElementNS(SVG, name), attributes)
  if (text !== undefined) element.textContent = text
  return element
}

function set(element, attributes) {
  Object.entries(attributes).forEach(([key, value]) => element.setAttribute(key, value))
  return element
}

// 把刻度的上限進位到好讀的整數，例如 37,200 → 40,000
function niceCeiling(value) {
  if (value <= 0) return 1

  const size = 10 ** Math.floor(Math.log10(value))
  const step = [1, 2, 4, 5, 6, 8, 10].find((candidate) => candidate * size >= value)
  return Math.max(step * size, 2)
}

// 沒有資料的日子把線斷開，不要連過去
function segments(points) {
  return points.reduce((list, point) => {
    if (!point) list.push([])
    else list.at(-1).push(point)
    return list
  }, [[]]).filter((segment) => segment.length)
}
