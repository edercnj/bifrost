const canvas = document.getElementById('bg')
const ctx = canvas.getContext('2d')
let width = 0
let height = 0
let rails = []
let pulses = []
let mouse = { x: -9999, y: -9999 }

function resize() {
  width = window.innerWidth
  height = window.innerHeight
  canvas.width = width
  canvas.height = height
  spawn()
}
function removeDbOutside() { document.querySelectorAll('.db-outside').forEach(el => el.remove()) }

function railAt(y, skew = 0) {
  const p0 = { x: 40, y }
  const p1 = { x: width * 0.35 + skew, y: y - 40 }
  const p2 = { x: width * 0.65 + skew, y: y + 40 }
  const p3 = { x: width - 40, y }
  return [p0, p1, p2, p3]
}
function buildRails() {
  rails = []
  const rows = Math.max(4, Math.min(8, Math.floor(height / 180)))
  for (let i = 0; i < rows; i++) {
    const y = (height * 0.2) + (i * (height * 0.6) / (rows - 1))
    rails.push(railAt(y, (i % 2 === 0 ? 1 : -1) * 40))
  }
}
function spawnPulseOn(ri) {
  const hues = [200, 165, 280]
  const speed = 0.0006 + Math.random() * 0.0012
  pulses.push({ rail: ri, t: 0, speed, hue: hues[Math.floor(Math.random() * hues.length)], splitDone: false })
}
function spawn() {
  buildRails()
  pulses = []
  for (let i = 0; i < rails.length; i++) {
    if (Math.random() < 0.8) spawnPulseOn(i)
  }
}

function bez(p0,p1,p2,p3,t){const u=1-t;const x=u*u*u*p0.x+3*u*u*t*p1.x+3*u*t*t*p2.x+t*t*t*p3.x;const y=u*u*u*p0.y+3*u*u*t*p1.y+3*u*t*t*p2.y+t*t*t*p3.y;return {x,y}}
function step() {
  ctx.clearRect(0, 0, width, height)
  ctx.strokeStyle = 'rgba(113,225,255,0.12)'
  ctx.lineWidth = 2
  for (let r of rails) {
    ctx.beginPath()
    const s = bez(r[0],r[1],r[2],r[3],0)
    ctx.moveTo(s.x,s.y)
    for (let t=0.05;t<=1;t+=0.05){const p=bez(r[0],r[1],r[2],r[3],t);ctx.lineTo(p.x,p.y)}
    ctx.stroke()
  }
  for (let i = 0; i < pulses.length; i++) {
    const p = pulses[i]
    const r = rails[p.rail]
    if (!r) continue
    p.t += p.speed
    if (!p.splitDone && p.t > 0.5) {
      const adj = Math.random() < 0.5 ? p.rail - 1 : p.rail + 1
      if (rails[adj]) { pulses.push({ rail: adj, t: p.t - 0.02, speed: p.speed * (0.9 + Math.random()*0.2), hue: p.hue, splitDone: true }) }
      p.splitDone = true
    }
    if (p.t >= 1) { pulses.splice(i,1); i--; continue }
    const pos = bez(r[0],r[1],r[2],r[3],p.t)
    const grad = ctx.createRadialGradient(pos.x,pos.y,0,pos.x,pos.y,6)
    grad.addColorStop(0, `hsla(${p.hue}, 90%, 70%, 0.9)`)
    grad.addColorStop(1, `hsla(${p.hue}, 90%, 50%, 0)`)
    ctx.globalCompositeOperation = 'lighter'
    ctx.fillStyle = grad
    ctx.beginPath()
    ctx.arc(pos.x,pos.y,6,0,Math.PI*2)
    ctx.fill()
    ctx.globalCompositeOperation = 'source-over'
  }
  if (pulses.length < rails.length * 2 && Math.random() < 0.04) spawnPulseOn(Math.floor(Math.random()*rails.length))
  requestAnimationFrame(step)
}

window.addEventListener('resize', resize)
window.addEventListener('mousemove', e => { mouse.x = e.clientX; mouse.y = e.clientY })
window.addEventListener('mouseleave', () => { mouse.x = -9999; mouse.y = -9999 })
resize()
step()

const io = new IntersectionObserver(entries => {
  entries.forEach(entry => {
    if (entry.isIntersecting) entry.target.classList.add('inview')
  })
}, { threshold: 0.15 })
document.querySelectorAll('[data-reveal]').forEach(el => io.observe(el))

document.querySelectorAll('.card').forEach(card => {
  let rect
  card.addEventListener('mouseenter', () => { rect = card.getBoundingClientRect() })
  card.addEventListener('mousemove', e => {
    const x = ((e.clientX - rect.left) / rect.width - 0.5) * 10
    const y = ((e.clientY - rect.top) / rect.height - 0.5) * -10
    card.style.transform = `translateY(-6px) rotateX(${y}deg) rotateY(${x}deg)`
  })
  card.addEventListener('mouseleave', () => { card.style.transform = '' })
})

let mitosisStarted = false
let sproutStarted = false
let cycleTimer = null
function startMitosis() {
  const archVisual = document.querySelector('.architecture .arch-visual')
  const sindri = document.querySelector('.global-divider.node.control') || document.querySelector('.group.control .node.control')
  if (!archVisual || !sindri) return
  const clouds = Array.from(document.querySelectorAll('.cloud'))
  const getPair = c => Array.from(c.querySelectorAll('.k8s'))
  const orderedK8s = []
  clouds.forEach(c => { const ks = getPair(c); if (ks[0]) orderedK8s.push(ks[0]) })
  clouds.forEach(c => { const ks = getPair(c); if (ks[1]) orderedK8s.push(ks[1]) })
  orderedK8s.forEach(k => k.classList.add('mitosis-hidden'))
  orderedK8s.forEach((k8s, idx) => {
    setTimeout(() => {
      sindri.classList.add('brokkr-labor')
      animateSpawnFromSindri(sindri, k8s, archVisual)
      setTimeout(() => { sproutForK8s(k8s) }, 900)
    }, idx * 1100)
  })
}

function animateClone(a, b, container) {
  const ra = a.getBoundingClientRect()
  const rb = b.getBoundingClientRect()
  const rc = container.getBoundingClientRect()
  const spark = document.createElement('div')
  spark.className = 'mitosis-spark'
  const sx = ra.left - rc.left + ra.width / 2
  const sy = ra.top - rc.top + ra.height / 2
  spark.style.left = sx + 'px'
  spark.style.top = sy + 'px'
  container.appendChild(spark)
  requestAnimationFrame(() => {
    const dx = rb.left - ra.left + rb.width / 2 - ra.width / 2
    const dy = rb.top - ra.top + rb.height / 2 - ra.height / 2
    spark.style.transform = `translate(${dx}px, ${dy}px) scale(1.2)`
    spark.style.opacity = '0'
  })
  setTimeout(() => {
    a.classList.remove('mitosis-source')
    spark.remove()
    b.classList.remove('mitosis-hidden')
    b.classList.add('mitosis-pop')
    setTimeout(() => { b.classList.remove('mitosis-pop') }, 800)
    drawAllLinks()
  }, 900)
}

function animateSpawnFromSindri(srcEl, targetEl, container) {
  const rs = srcEl.getBoundingClientRect()
  const rt = targetEl.getBoundingClientRect()
  const rc = container.getBoundingClientRect()
  const spark = document.createElement('div')
  spark.className = 'mitosis-spark'
  const sx = rs.left - rc.left + rs.width / 2
  const sy = rs.top - rc.top + rs.height / 2
  spark.style.left = sx + 'px'
  spark.style.top = sy + 'px'
  spark.style.opacity = '1'
  container.appendChild(spark)
  requestAnimationFrame(() => {
    const dx = rt.left - rs.left + rt.width / 2 - rs.width / 2
    const dy = rt.top - rs.top + rt.height / 2 - rs.height / 2
    spark.style.transform = `translate(${dx}px, ${dy}px) scale(1.2)`
    setTimeout(() => { spark.style.opacity = '0' }, 450)
  })
  setTimeout(() => {
    srcEl.classList.remove('brokkr-labor')
    spark.remove()
    targetEl.classList.remove('mitosis-hidden')
    targetEl.classList.add('mitosis-pop')
    setTimeout(() => { targetEl.classList.remove('mitosis-pop') }, 800)
  }, 900)
}

const arch = document.querySelector('.architecture .arch-wrap')
if (arch) {
  const archIO = new IntersectionObserver(entries => {
    entries.forEach(e => {
      if (e.isIntersecting && !cycleTimer) {
        runCycle()
        cycleTimer = setInterval(runCycle, 35000)
      }
    })
  }, { threshold: 0.3 })
  archIO.observe(arch)
}

const visual = document.querySelector('.architecture .arch-visual')
if (visual && typeof ResizeObserver !== 'undefined') {
  const ro = new ResizeObserver(() => { drawAllLinks() })
  ro.observe(visual)
  document.querySelectorAll('.namespaces').forEach(ns => ro.observe(ns))
}

function drawAllLinks() {
  const visual = document.querySelector('.architecture .arch-visual')
  const svg = visual.querySelector('.links')
  if (!svg) return
  while (svg.firstChild) svg.removeChild(svg.firstChild)
  const w = visual.offsetWidth
  const h = visual.scrollHeight
  const r = visual.getBoundingClientRect()
  svg.setAttribute('viewBox', `0 0 ${w} ${h}`)
  svg.setAttribute('width', w)
  svg.setAttribute('height', h)

  const defs = document.createElementNS('http://www.w3.org/2000/svg', 'defs')
  const marker = document.createElementNS('http://www.w3.org/2000/svg', 'marker')
  marker.setAttribute('id', 'arrowhead')
  marker.setAttribute('markerUnits', 'userSpaceOnUse')
  marker.setAttribute('viewBox', '0 0 12 12')
  marker.setAttribute('refX', '10')
  marker.setAttribute('refY', '6')
  marker.setAttribute('markerWidth', '12')
  marker.setAttribute('markerHeight', '12')
  marker.setAttribute('orient', 'auto')
  const mpath = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  mpath.setAttribute('d', 'M 0 0 L 12 6 L 0 12 L 3 6 Z')
  mpath.setAttribute('fill', 'rgba(113,225,255,0.75)')
  marker.appendChild(mpath)
  const markerUp = document.createElementNS('http://www.w3.org/2000/svg', 'marker')
  markerUp.setAttribute('id', 'arrowhead_up')
  markerUp.setAttribute('markerUnits', 'userSpaceOnUse')
  markerUp.setAttribute('viewBox', '0 0 12 12')
  markerUp.setAttribute('refX', '0')
  markerUp.setAttribute('refY', '6')
  markerUp.setAttribute('markerWidth', '12')
  markerUp.setAttribute('markerHeight', '12')
  markerUp.setAttribute('orient', 'auto')
  const mpathUp = document.createElementNS('http://www.w3.org/2000/svg', 'path')
  mpathUp.setAttribute('d', 'M 12 0 L 0 6 L 12 12 L 9 6 Z')
  mpathUp.setAttribute('fill', 'rgba(113,225,255,0.75)')
  markerUp.appendChild(mpathUp)
  defs.appendChild(marker)
  defs.appendChild(markerUp)
  svg.appendChild(defs)

  const clouds = Array.from(document.querySelectorAll('.cloud'))

  clouds.forEach(cloud => {
    const k8sList = cloud.querySelectorAll('.k8s')
    k8sList.forEach(k8s => {
      const namespaces = Array.from(k8s.querySelectorAll('.namespaces .namespace'))
      const ingress = k8s.querySelector('.node.local.ingress-cluster')
      const ir = ingress ? ingress.getBoundingClientRect() : null
      namespaces.forEach((ns, idx) => {
        if (ns.classList.contains('sprout-hidden') || window.getComputedStyle(ns).opacity === '0') return
        if (ingress && ir) {
          const nr = ns.getBoundingClientRect()
          let sx, sy, dx, dy
          sx = ir.left - r.left + ir.width / 2
          sy = ir.bottom - r.top
          dx = nr.left - r.left + nr.width / 2
          dy = nr.top - r.top
          if (sx !== undefined) {
            const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
            path.setAttribute('class', 'link')
            const distY = Math.abs(dy - sy)
            const c1x = sx
            const c1y = sy + (dy > sy ? distY * 0.45 : -distY * 0.45)
            const c2x = dx
            const c2y = dy - (dy > sy ? distY * 0.45 : -distY * 0.45)
            path.setAttribute('d', `M ${sx} ${sy} C ${c1x} ${c1y}, ${c2x} ${c2y}, ${dx} ${dy}`)
            path.setAttribute('stroke-dasharray', 'none')
            path.setAttribute('marker-end', 'url(#arrowhead)')
            svg.appendChild(path)
          }
        }
        const work = ns.querySelector('.node.cell-work')
        const sidecar = ns.querySelector('.node.cell-side')
        if (work && sidecar) {
          const wr = work.getBoundingClientRect()
          const sr = sidecar.getBoundingClientRect()
          const sx = wr.left - r.left + wr.width / 2
          const sy = wr.bottom - r.top
          const dx = sr.left - r.left + sr.width / 2
          const dy = sr.top - r.top
          const arrow = document.createElementNS('http://www.w3.org/2000/svg', 'path')
          arrow.setAttribute('class', 'link')
          const distY = Math.abs(dy - sy)
          const c1x = sx
          const c1y = sy + (dy > sy ? distY * 0.45 : -distY * 0.45)
          const c2x = dx
          const c2y = dy - (dy > sy ? distY * 0.45 : -distY * 0.45)
          arrow.setAttribute('d', `M ${sx} ${sy} C ${c1x} ${c1y}, ${c2x} ${c2y}, ${dx} ${dy}`)
          arrow.setAttribute('stroke-dasharray', 'none')
          arrow.setAttribute('marker-end', 'url(#arrowhead)')
          svg.appendChild(arrow)
        }

        const cylinder = ns.querySelector('.node.cylinder')
        if (sidecar && cylinder) {
          const sr = sidecar.getBoundingClientRect()
          const cr = cylinder.getBoundingClientRect()
          const sx = sr.left - r.left + sr.width / 2
          const sy = sr.top - r.top
          const dx = cr.left - r.left + cr.width / 2
          const dy = cr.bottom - r.top
          const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
          path.setAttribute('class', 'link')
          path.setAttribute('d', `M ${sx} ${sy} L ${dx} ${dy}`)
          path.setAttribute('stroke-dasharray', 'none')
          path.setAttribute('marker-end', 'url(#arrowhead_up)')
          svg.appendChild(path)
        }

        const container = k8s.querySelector('.namespaces')
        const nsWide = container ? container.querySelector('.ns-wide-outside') : null
        if (sidecar && nsWide) {
          const sr = sidecar.getBoundingClientRect()
          const dr = nsWide.getBoundingClientRect()
          const sx = sr.left - r.left + sr.width / 2
          const sy = sr.bottom - r.top
          const dx = dr.left - r.left + dr.width / 2
          const dy = dr.top - r.top
          const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
          path.setAttribute('class', 'link')
          path.setAttribute('d', `M ${sx} ${sy} L ${dx} ${dy}`)
          path.setAttribute('stroke-dasharray', 'none')
          path.setAttribute('marker-end', 'url(#arrowhead)')
          svg.appendChild(path)
        }

        const nsBox = ns.querySelector('.node.ns-box')
        if (sidecar && nsBox) {
          const sr = sidecar.getBoundingClientRect()
          const br = nsBox.getBoundingClientRect()
          const sx = sr.left - r.left + sr.width / 2
          const sy = sr.top - r.top
          const dx = br.left - r.left + br.width / 2
          const dy = br.bottom - r.top
          const path = document.createElementNS('http://www.w3.org/2000/svg', 'path')
          path.setAttribute('class', 'link')
          path.setAttribute('d', `M ${sx} ${sy} L ${dx} ${dy}`)
          path.setAttribute('stroke-dasharray', 'none')
          path.setAttribute('marker-end', 'url(#arrowhead_up)')
          svg.appendChild(path)
        }
      })
    })
  })

  const waf = document.querySelector('.group.edge .node.edge.full') || Array.from(document.querySelectorAll('.group.edge .node.edge')).find(n => /Global\s*WAF/i.test(n.textContent || ''))
  if (waf) {
    const wr = waf.getBoundingClientRect()
    const dxTop = wr.left - r.left + wr.width / 2
    const dyTop = wr.top - r.top
    const dxBottom = wr.left - r.left + wr.width / 2
    const dyBottom = wr.bottom - r.top
    const visibleDevices = Array.from(document.querySelectorAll('.group.devices .node.device')).filter(d => !d.classList.contains('sprout-hidden') && window.getComputedStyle(d).opacity !== '0')
    const ingresses = Array.from(document.querySelectorAll('.cloud .k8s .node.local.ingress-cluster'))
    ingresses.forEach((ing, ii) => {
      const d1 = visibleDevices[ii * 2]
      const d2 = visibleDevices[ii * 2 + 1]
      ;[d1, d2].forEach(dev => {
        if (!dev) return
        const dr = dev.getBoundingClientRect()
        const sx = dr.left - r.left + dr.width / 2
        const sy = dr.bottom - r.top
        const p = document.createElementNS('http://www.w3.org/2000/svg', 'path')
        p.setAttribute('class', 'link')
        p.setAttribute('d', `M ${sx} ${sy} L ${dxTop} ${dyTop}`)
        p.setAttribute('stroke-dasharray', 'none')
        p.setAttribute('marker-end', 'url(#arrowhead)')
        svg.appendChild(p)
      })
    })

    const ordered = Array.from(document.querySelectorAll('.cloud .k8s')).map(k => {
      const t = k.querySelector('.k8s-title')?.textContent || ''
      const m = t.match(/Cluster\s*Kubernetes\s*([A-F])(2)?/i)
      const letter = (m?.[1] || '').toUpperCase()
      const is2 = !!m?.[2]
      const ingress = k.querySelector('.node.local.ingress-cluster')
      return { ingress, letter, is2 }
    }).filter(x => x.ingress && x.letter)
    const orderMap = { A: 0, B: 1, C: 2, D: 3, E: 4, F: 5 }
    ordered.sort((a, b) => {
      const la = orderMap[a.letter] ?? 99
      const lb = orderMap[b.letter] ?? 99
      if (la !== lb) return la - lb
      return (a.is2 ? 1 : 0) - (b.is2 ? 0 : 1)
    })
    ordered.forEach(({ ingress }) => {
      const k8sEl = ingress.closest('.k8s')
      const k8sVisible = k8sEl && !k8sEl.classList.contains('mitosis-hidden') && window.getComputedStyle(k8sEl).opacity !== '0'
      if (!k8sVisible) return
      const count = parseInt(ingress.dataset.wafLinks || '0') || 0
      for (let i = 0; i < count; i++) {
        const ir = ingress.getBoundingClientRect()
        const dx = ir.left - r.left + ir.width / 2
        const dy = ir.top - r.top
        const pw = document.createElementNS('http://www.w3.org/2000/svg', 'path')
        pw.setAttribute('class', 'link')
        pw.setAttribute('d', `M ${dxBottom} ${dyBottom} L ${dx} ${dy}`)
        pw.setAttribute('stroke-dasharray', 'none')
        pw.setAttribute('marker-end', 'url(#arrowhead)')
        svg.appendChild(pw)
      }
    })
  }
}

window.addEventListener('resize', () => { placeNsWide(); drawAllLinks() })
document.addEventListener('DOMContentLoaded', () => { setupSprout(); drawAllLinks() })
setTimeout(() => { setupSprout(); drawAllLinks() }, 300)
function removeNsId() { document.querySelectorAll('.namespace .ns-id').forEach(el => el.remove()) }
function setNamespaceLabels() {
  const k8sList = Array.from(document.querySelectorAll('.k8s'))
  const counts = {}
  k8sList.forEach(k8s => {
    const title = k8s.querySelector('.k8s-title')?.textContent?.trim() || ''
    const mCluster = title.match(/Cluster\s*Kubernetes\s*([A-F])/i)
    const mStump = title.match(/Stump\s*([A-F])/i)
    const letter = (mCluster?.[1] || mStump?.[1] || '').toUpperCase()
    if (!letter) return
    counts[letter] = counts[letter] || 0
    const namespaces = Array.from(k8s.querySelectorAll('.namespaces .namespace'))
    namespaces.forEach((ns, idx) => {
      const num = counts[letter] + idx + 1
      const code = `${letter}${num}`
      const huginn = ns.querySelector('.node.cell-work')
      const sidecar = ns.querySelector('.node.cell-side')
      const db = ns.querySelector('.node.db')
      if (huginn) huginn.textContent = `Huginn ${code}`
      if (sidecar) sidecar.textContent = 'Yggdrasil Sidecar'
      if (db) { db.textContent = `YugabyteDB ${code}`; db.style.display = '' }
    })
    counts[letter] += namespaces.length
  })
}
function placeNsWide() {
  const allK8s = Array.from(document.querySelectorAll('.cloud .k8s'))
  document.querySelectorAll('.k8s').forEach(k8s => {
    const container = k8s.querySelector('.namespaces')
    if (!container) return
    const cr = container.getBoundingClientRect()
    const namespaces = Array.from(container.querySelectorAll('.namespace'))
    namespaces.forEach((ns, idx) => {
      const inside = ns.querySelector('.node.ns-wide')
      if (inside) inside.remove()
      let outside = container.querySelector(`.ns-wide-outside[data-ns-index="${idx}"]`)
      if (idx !== 0) { if (outside) outside.remove(); return }
      const nsLeft = ns.offsetLeft
      const nsWidth = ns.offsetWidth
      if (!outside) {
        outside = document.createElement('div')
        outside.className = 'node ns-wide ns-wide-outside'
        outside.setAttribute('data-ns-index', String(idx))
        container.appendChild(outside)
      }
      const ingress = k8s.querySelector('.ingress-cluster')
      const cw = container.clientWidth
      const pad = 8
      const w0 = ingress ? ingress.offsetWidth : nsWidth
      const w = Math.max(0, Math.min(w0, cw - pad * 2))
      let lx = nsLeft + (nsWidth - w) / 2
      lx = Math.max(pad, Math.min(lx, cw - w - pad))
      const gi = allK8s.indexOf(k8s)
      const letters = ['A','B','C','D','E','F']
      const letter = letters[gi] || letters[(gi % letters.length)]
      outside.textContent = `Yggdrasil Database ${letter}`
      outside.style.left = lx + 'px'
      outside.style.width = w + 'px'
      const outH = outside.offsetHeight
      const bottomGap = 48
      const nsGap = 8
      const topAligned = Math.max(ns.offsetTop + ns.offsetHeight + nsGap, k8s.offsetHeight - outH - bottomGap - container.offsetTop)
      outside.style.top = topAligned + 'px'
    })
  })
}
function removeDbNodes() {
  document.querySelectorAll('.namespaces .namespace .node.db').forEach(el => el.remove())
}
function removeNsWideOutside() {
  document.querySelectorAll('.ns-wide-outside, .node.ns-wide').forEach(el => el.remove())
}
function moveDbOutside() {
  document.querySelectorAll('.k8s').forEach(k8s => {
    const container = k8s.querySelector('.namespaces')
    if (!container) return
    const cr = container.getBoundingClientRect()
    const namespaces = Array.from(container.querySelectorAll('.namespace'))
    namespaces.forEach((ns, idx) => {
      const db = ns.querySelector('.node.db')
      if (!db) return
      let outside = container.querySelector(`.db-outside[data-ns-index="${idx}"]`)
      const nr = ns.getBoundingClientRect()
      const x = nr.left - cr.left + nr.width / 2
      const y = nr.bottom - cr.top + 6
      if (!outside) {
        outside = document.createElement('div')
        outside.className = 'node db db-outside'
        outside.setAttribute('data-ns-index', String(idx))
        outside.textContent = db.textContent
        container.appendChild(outside)
      }
      outside.style.left = x + 'px'
      outside.style.top = y + 'px'
      db.style.display = 'none'
    })
  })
}
function injectCylinders() {
  document.querySelectorAll('.k8s .namespaces .namespace').forEach(ns => {
    if (ns.querySelector('.node.cylinder')) return
    const cyl = document.createElement('div')
    cyl.className = 'node cylinder'
    cyl.textContent = 'PVC'
    ns.appendChild(cyl)
  })
}
function placeCylinders() {
  document.querySelectorAll('.k8s .namespaces .namespace').forEach(ns => {
    const cyl = ns.querySelector('.node.cylinder')
    if (!cyl) return
    const left = 6
    const ch = cyl.offsetHeight
    const nh = ns.clientHeight
    const top = Math.max(0, (nh - ch) / 2)
    cyl.style.left = left + 'px'
    cyl.style.top = top + 'px'
  })
}
function injectNsBoxes() {
  document.querySelectorAll('.k8s .namespaces .namespace').forEach(ns => {
    if (ns.querySelector('.node.ns-box')) return
    const box = document.createElement('div')
    box.className = 'node ns-box'
    box.textContent = 'Cache'
    ns.appendChild(box)
  })
}
function placeNsBoxes() {
  document.querySelectorAll('.k8s .namespaces .namespace').forEach(ns => {
    const box = ns.querySelector('.node.ns-box')
    const cyl = ns.querySelector('.node.cylinder')
    if (!box || !cyl) return
    box.style.width = cyl.offsetWidth + 'px'
    box.style.height = cyl.offsetHeight + 'px'
    const nh = ns.clientHeight
    const bw = cyl.offsetWidth
    const bh = cyl.offsetHeight
    const rightGap = 12
    const left = Math.max(0, ns.clientWidth - bw - rightGap)
    const top = Math.max(0, (nh - bh) / 2)
    box.style.left = left + 'px'
    box.style.top = top + 'px'
  })
}
document.addEventListener('DOMContentLoaded', () => { removeNsId(); setNamespaceLabels(); setDeviceLabels(); placeNsWide(); removeDbNodes(); drawAllLinks() })
document.addEventListener('DOMContentLoaded', () => { injectCylinders(); placeCylinders(); injectNsBoxes(); placeNsBoxes() })
window.addEventListener('resize', () => { placeCylinders(); placeNsBoxes() })
function setupDevicesHidden() {
  document.querySelectorAll('.group.devices .node.device').forEach(d => {
    d.classList.add('sprout-hidden')
    d.classList.remove('mitosis-pop')
  })
}
function setDeviceLabels() {
  const devices = Array.from(document.querySelectorAll('.group.devices .node.device')).filter(d => d.dataset.empty !== 'true')
  devices.forEach((d, i) => { d.textContent = `Muninn SDK ${i + 1}` })
}
function setupSprout() {
  document.querySelectorAll('.k8s .namespaces .namespace').forEach(ns => {
    ns.classList.add('sprout-hidden')
    ns.classList.remove('sprout-animating')
    ns.classList.remove('mitosis-pop')
    ns.style.opacity = '0'
    ns.style.clipPath = 'circle(0% at 50% 50%)'
    ns.style.transform = ''
    ns.style.filter = ''
  })
}

function startSprout() {
  const clouds = Array.from(document.querySelectorAll('.cloud'))
  clouds.forEach((cloud, ci) => {
    const k8sList = Array.from(cloud.querySelectorAll('.k8s'))
    k8sList.forEach((k8s, ki) => {
      const brokkr = k8s.querySelector('.node.local.brokkr')
      if (!brokkr) return
      const namespaces = Array.from(k8s.querySelectorAll('.namespaces .namespace'))
      namespaces.forEach((ns, ni) => {
        setTimeout(() => { animateSprout(brokkr, ns, k8s) }, ci * 1200 + ki * 900 + ni * 700)
      })
    })
  })
}
function sproutForK8s(k8s) {
  const brokkr = k8s.querySelector('.node.local.brokkr')
  if (!brokkr) return
  const namespaces = Array.from(k8s.querySelectorAll('.namespaces .namespace'))
  namespaces.forEach((ns, ni) => { setTimeout(() => { animateSprout(brokkr, ns, k8s) }, ni * 700) })
}

function animateSprout(srcEl, nsEl, container) {
  const rc = container.getBoundingClientRect()
  const rs = srcEl.getBoundingClientRect()
  const rn = nsEl.getBoundingClientRect()
  const sx = rs.left - rc.left + rs.width / 2
  const sy = rs.top - rc.top + rs.height / 2
  const dx = rn.left - rs.left + rn.width / 2 - rs.width / 2
  const dy = rn.top - rs.top + rn.height / 2 - rs.height / 2
  const spark = document.createElement('div')
  spark.className = 'mitosis-spark'
  spark.style.left = sx + 'px'
  spark.style.top = sy + 'px'
  spark.style.opacity = '1'
  container.appendChild(spark)

  srcEl.classList.add('brokkr-labor')
  nsEl.classList.add('sprout-hidden')
  nsEl.style.transform = `translate(${dx}px, ${dy}px)`
  nsEl.style.clipPath = 'circle(0% at 50% 50%)'
  requestAnimationFrame(() => {
    spark.style.transform = `translate(${dx}px, ${dy}px) scale(1.1)`
    setTimeout(() => { spark.style.opacity = '0' }, 450)
    nsEl.classList.add('sprout-animating')
    nsEl.style.filter = 'blur(0)'
    nsEl.style.transform = 'translate(0px, 0px)'
    nsEl.style.clipPath = 'circle(100% at 50% 50%)'
  })
  setTimeout(() => {
    spark.remove()
    srcEl.classList.remove('brokkr-labor')
    nsEl.classList.remove('sprout-hidden')
    nsEl.classList.remove('sprout-animating')
    nsEl.style.opacity = '1'
    nsEl.classList.add('mitosis-pop')
      setTimeout(() => {
        nsEl.classList.remove('mitosis-pop')
        nsEl.style.clipPath = ''
        nsEl.style.transform = ''
        nsEl.style.filter = ''
        setNamespaceLabels()
        placeNsWide()
        removeDbNodes()
        injectCylinders(); placeCylinders(); injectNsBoxes(); placeNsBoxes()
        drawAllLinks()
      }, 800)
  }, 900)
}

function resetCycle() {
  document.querySelectorAll('.cloud').forEach(cloud => {
    const k8s = cloud.querySelectorAll('.k8s')
    k8s.forEach(k => { k.classList.add('mitosis-hidden'); k.classList.remove('mitosis-pop'); k.classList.remove('mitosis-source') })
    cloud.querySelectorAll('.k8s .namespaces .namespace').forEach(ns => {
      ns.classList.add('sprout-hidden')
      ns.classList.remove('sprout-animating')
      ns.classList.remove('mitosis-pop')
      ns.style.opacity = '0'
      ns.style.clipPath = 'circle(0% at 50% 50%)'
      ns.style.transform = ''
      ns.style.filter = ''
    })
  })
  document.querySelectorAll('.mitosis-spark').forEach(s => s.remove())
  document.querySelectorAll('.architecture .arch-visual .links').forEach(svg => {
    while (svg.firstChild) svg.removeChild(svg.firstChild)
  })
  document.querySelectorAll('.group.devices .node.device').forEach(d => {
    d.classList.add('sprout-hidden')
    d.classList.remove('mitosis-pop')
  })
}

function runCycle() {
  resetCycle()
  startMitosis()
  scheduleDeviceReveal()
  setTimeout(() => { drawAllLinks() }, 9600)
}

function revealDevicesSequentially() {
  const devices = Array.from(document.querySelectorAll('.group.devices .node.device'))
  devices.forEach((d, i) => {
    setTimeout(() => {
      d.classList.remove('sprout-hidden')
      d.classList.add('mitosis-pop')
      setTimeout(() => { d.classList.remove('mitosis-pop') }, 800)
      drawAllLinks()
    }, i * 650)
  })
}

function scheduleDeviceReveal() {
  const clouds = Array.from(document.querySelectorAll('.cloud'))
  const getPair = c => Array.from(c.querySelectorAll('.k8s'))
  const orderedK8s = []
  clouds.forEach(c => { const ks = getPair(c); if (ks[0]) orderedK8s.push(ks[0]) })
  clouds.forEach(c => { const ks = getPair(c); if (ks[1]) orderedK8s.push(ks[1]) })
  const lastIdx = orderedK8s.length - 1
  const lastK8s = lastIdx >= 0 ? orderedK8s[lastIdx] : null
  const nsCount = lastK8s ? lastK8s.querySelectorAll('.namespaces .namespace').length : 0
  const spawnDelay = Math.max(0, lastIdx) * 1100
  const sproutStart = 900
  const perNsDelay = Math.max(0, nsCount - 1) * 700
  const animDur = 900
  const popDur = 800
  const buffer = 300
  const totalDelay = spawnDelay + sproutStart + perNsDelay + animDur + popDur + buffer
  setTimeout(() => { revealDevicesSequentially() }, totalDelay)

  const deviceCount = document.querySelectorAll('.group.devices .node.device').length
  const revealWindow = deviceCount * 650 + 1200
  setTimeout(() => {
    document.querySelectorAll('.group.devices .node.device').forEach(d => {
      if (d.classList.contains('sprout-hidden') || window.getComputedStyle(d).opacity === '0') {
        d.classList.remove('sprout-hidden')
      }
    })
    drawAllLinks()
  }, totalDelay + revealWindow)
}

document.addEventListener('DOMContentLoaded', () => { setupDevicesHidden() })
let wafIngressTimer
function startWafIngressLinkSequence() {
  if (wafIngressTimer) { clearInterval(wafIngressTimer); wafIngressTimer = null }
  const ordered = Array.from(document.querySelectorAll('.cloud .k8s')).map(k => {
    const t = k.querySelector('.k8s-title')?.textContent || ''
    const m = t.match(/Cluster\s*Kubernetes\s*([A-F])(2)?/i)
    const letter = (m?.[1] || '').toUpperCase()
    const is2 = !!m?.[2]
    const ingress = k.querySelector('.node.local.ingress-cluster')
    return { ingress, letter, is2 }
  }).filter(x => x.ingress && x.letter)
  const orderMap = { A: 0, B: 1, C: 2, D: 3, E: 4, F: 5 }
  ordered.sort((a, b) => {
    const la = orderMap[a.letter] ?? 99
    const lb = orderMap[b.letter] ?? 99
    if (la !== lb) return la - lb
    return (a.is2 ? 1 : 0) - (b.is2 ? 0 : 1)
  })
  let idx = 0
  wafIngressTimer = setInterval(() => {
    const devices = Array.from(document.querySelectorAll('.group.devices .node.device'))
    const visibleDevices = devices.filter(d => !d.classList.contains('sprout-hidden') && window.getComputedStyle(d).opacity !== '0')
    const allSdkReady = visibleDevices.length >= devices.length
    const done = ordered.every(o => (parseInt(o.ingress.dataset.wafLinks || '0') || 0) >= 2)
    if (done) { clearInterval(wafIngressTimer); wafIngressTimer = null; return }
    if (!allSdkReady) return
    const o = ordered[idx]
    if (o) {
      const k8sEl = o.ingress.closest('.k8s')
      const k8sVisible = k8sEl && !k8sEl.classList.contains('mitosis-hidden') && window.getComputedStyle(k8sEl).opacity !== '0'
      if (!k8sVisible) { idx = (idx + 1) % ordered.length; return }
      const c = parseInt(o.ingress.dataset.wafLinks || '0') || 0
      if (c < 2) { o.ingress.dataset.wafLinks = String(c + 1); drawAllLinks() }
    }
    idx = (idx + 1) % ordered.length
  }, 900)
}
document.addEventListener('DOMContentLoaded', () => { startWafIngressLinkSequence() })
