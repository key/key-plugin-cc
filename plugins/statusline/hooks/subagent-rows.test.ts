import type { AgentInfo } from 'claude-code'
import { expect, mock, test } from 'claude-code/testing'

const strip = (s: string | undefined) => (s ?? '').replace(/\u001b\[[0-9;]*m/g, '')

const agent = (over: Partial<AgentInfo>) => ({
  id: 'a1',
  description: 'look around',
  type: 'Explore',
  status: 'running' as const,
  kind: 'local_agent' as const,
  taskStatus: 'running' as const,
  label: 'look around',
  startTime: 0,
  cwd: '/tmp',
  tokenCount: 0,
  tokenSamples: [] as number[],
  hasRow: true,
  isHidden: false,
  rowIds: ['a1'],
  ...over,
})

for (const surface of ['terminal', 'desktop'] as const) {
  test(`${surface}: a running agent shows name, elapsed time and tokens`, async ($, on) => {
    let seen: { body?: string; isHidden?: boolean } = {}
    on('ui.render', { component: 'AgentRow' }, (_, e, next) => {
      seen = e.props
      return next(e)
    })
    const now = mock.clock(on, { now: 1_700_000_000_000 }).now()
    const ui = await $.ui.mount({
      plugin: 'statusline',
      surface,
      component: 'AgentRow',
      props: agent({ name: 'researcher', startTime: now - 125_000, tokenCount: 12_345 }),
    })

    expect(seen.isHidden).toBe(false)
    expect(strip(seen.body)).toBe('🤖 researcher  ⏱️ 2m5s  🧠 12.3k')
    await ui.unmount()
  })

  test(`${surface}: an agent that is not running is hidden`, async ($, on) => {
    let seen: { body?: string; isHidden?: boolean } = {}
    on('ui.render', { component: 'AgentRow' }, (_, e, next) => {
      seen = e.props
      return next(e)
    })
    const ui = await $.ui.mount({
      plugin: 'statusline',
      surface,
      component: 'AgentRow',
      props: agent({ status: 'completed', taskStatus: 'completed' }),
    })

    expect(seen.isHidden).toBe(true)
    await ui.unmount()
  })
}
