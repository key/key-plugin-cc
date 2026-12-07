import type { AgentStatus, Register } from 'claude-code'

// Replaces the deprecated `subagentStatusLine` setting. Each running subagent
// row shows two lines:
//   🤖 name (type)  ● status  🧩 model  ⏱️ elapsed  🧠 tokens pct%
//      📝 task description
// Rows of agents that are not running are hidden.

const ESC = '\u001b'
const bold = (code: string, s: string) => `${ESC}[1;${code}m${s}${ESC}[0m`
const dim = (s: string) => `${ESC}[2m${s}${ESC}[0m`

// green < 1m / yellow < 3m / red >= 3m
const durColor = (s: number) => (s >= 180 ? '31' : s >= 60 ? '33' : '32')
// green < 10k / yellow < 50k / red >= 50k
const tokColor = (n: number) => (n >= 50000 ? '31' : n >= 10000 ? '33' : '32')
// green < 50% / yellow < 80% / red >= 80%, as the main statusline's bars
const pctColor = (p: number) => (p >= 80 ? '31' : p >= 50 ? '33' : '32')

const STATUS: Partial<Record<AgentStatus, string>> = {
  running: bold('32', '● running'),
  waiting: bold('33', '◐ waiting'),
  idle: dim('○ idle'),
  pending: dim('… pending'),
}

const fmtTokens = (n: number) =>
  n >= 1000 ? `${Math.floor(n / 100) / 10}k` : String(n)

const fmtDur = (s: number) => {
  if (!(s >= 0)) return ''
  const sec = Math.floor(s)
  return sec >= 60 ? `${Math.floor(sec / 60)}m${sec % 60}s` : `${sec}s`
}

const fmtModel = (id: string) => id.replace(/^claude-/, '')

export const register: Register = on => {
  on('ui.render', { component: 'AgentRow' }, async ($, e, next) => {
    const p = e.props
    if (p.taskStatus !== 'running') {
      return next({ ...e, props: { ...p, isHidden: true } })
    }
    const now = await $.clock.now()
    const secs = (now - p.startTime) / 1000
    const dur = fmtDur(secs)
    const tok = p.tokenCount ?? 0
    const pct = p.contextWindowSize
      ? Math.round((tok / p.contextWindowSize) * 100)
      : undefined

    const parts = [
      `🤖 ${bold('96', p.name ?? p.type)}` + (p.name ? ` ${dim(`(${p.type})`)}` : ''),
      STATUS[p.status] ?? dim(p.status),
      p.model ? `🧩 ${fmtModel(p.model)}` : '',
      dur ? `⏱️ ${bold(durColor(secs), dur)}` : '',
      pct === undefined
        ? `🧠 ${bold(tokColor(tok), fmtTokens(tok))}`
        : `🧠 ${bold(pctColor(pct), `${fmtTokens(tok)} ${pct}%`)}`,
    ]
    const line1 = parts.filter(Boolean).join('  ')
    const desc = p.description.replace(/\s+/g, ' ').trim()
    const body = desc ? `${line1}\n   ${dim(`📝 ${desc}`)}` : line1

    return next({ ...e, props: { ...p, body, isHidden: false } })
  })
}
