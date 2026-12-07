import type { Register } from 'claude-code'

// Replaces the deprecated `subagentStatusLine` setting: each subagent row in the
// agent list shows "🤖 name  ⏱️ elapsed  🧠 tokens", and rows that are not running
// are hidden.

const ESC = '\u001b'
const bold = (code: string, s: string) => `${ESC}[1;${code}m${s}${ESC}[0m`

// green < 1m / yellow < 3m / red >= 3m
const durColor = (s: number) => (s >= 180 ? '31' : s >= 60 ? '33' : '32')
// green < 10k / yellow < 50k / red >= 50k
const tokColor = (n: number) => (n >= 50000 ? '31' : n >= 10000 ? '33' : '32')

const fmtTokens = (n: number) =>
  n >= 1000 ? `${Math.floor(n / 100) / 10}k` : String(n)

const fmtDur = (s: number) => {
  if (!(s >= 0)) return ''
  const sec = Math.floor(s)
  return sec >= 60 ? `${Math.floor(sec / 60)}m${sec % 60}s` : `${sec}s`
}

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
    const body =
      `🤖 ${bold('96', p.name ?? p.type ?? 'agent')}` +
      (dur ? `  ⏱️ ${bold(durColor(secs), dur)}` : '') +
      `  🧠 ${bold(tokColor(tok), fmtTokens(tok))}`
    return next({ ...e, props: { ...p, body, isHidden: false } })
  })
}
