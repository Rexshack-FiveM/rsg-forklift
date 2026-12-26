// The worker's panel. Shows whatever the job sends.
const root = document.getElementById('panel')

function h(tag, cls, ...kids) {
  const el = document.createElement(tag)
  if (cls) el.className = cls
  el.append(...kids)
  return el
}
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US')
const row = (cls, label, value) => h('div', 'mrow ' + cls, h('span', '', label), h('b', '', value))

function draw(d) {
  const t = d.text
  const parts = [h('h1', '', t.title), h('div', 'status', t.status), row('big', t.van, d.van + ' / ' + d.vans)]
  parts.push(h('ol', 'belt', ...d.belt.map((name) => h('li', name ? 'on' : '', name || t.empty))))
  if (d.mix) parts.push(h('div', 'mix ' + d.mix, d.mix === 'same' ? t.same : t.mixed))
  if (d.near) parts.push(row('', t.near, d.near))
  parts.push(h('div', 'foot', row('', t.done, String(d.done)), row('', t.total, money(d.total))))
  root.className = ['right', 'left', 'top-left', 'top'].includes(d.position) ? d.position : 'right'
  root.replaceChildren(...parts)
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'hide') root.hidden = true
  if (data.action === 'panel') { draw(data); root.hidden = false }
})
