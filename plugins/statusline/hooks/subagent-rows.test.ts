import type { AgentInfo } from 'claude-code'
import type { TestBody } from 'claude-code/testing'
import { expect, mock, test } from 'claude-code/testing'

const strip = (s: string | undefined) => (s ?? '').replace(/\u001b\[[0-9;]*m/g, '')

const NOW = 1_700_000_000_000

const agent = (over: Partial<AgentInfo>) => ({
  id: 'a1',
  description: 'look around',
  type: 'Explore',
  status: 'running' as const,
  kind: 'local_agent' as const,
  taskStatus: 'running' as const,
  label: 'look around',
  startTime: NOW,
  cwd: '/tmp',
  tokenCount: 0,
  tokenSamples: [] as number[],
  hasRow: true,
  isHidden: false,
  rowIds: ['a1'],
  ...over,
})

type Seen = { body?: string; isHidden?: boolean }

const draw = async (
  $: Parameters<TestBody>[0],
  on: Parameters<TestBody>[1],
  surface: 'terminal' | 'desktop',
  over: Partial<AgentInfo>,
): Promise<Seen> => {
  let seen: Seen = {}
  on('ui.render', { component: 'AgentRow' }, (_, e, next) => {
    seen = e.props
    return next(e)
  })
  mock.clock(on, { now: NOW })
  const ui = await $.ui.mount({
    plugin: 'statusline',
    surface,
    component: 'AgentRow',
    props: agent(over),
  })
  await ui.unmount()
  return seen
}

for (const surface of ['terminal', 'desktop'] as const) {
  test(`${surface}: a running agent shows name, type, status, model, time, context and task`, async ($, on) => {
    const seen = await draw($, on, surface, {
      name: 'researcher',
      description: 'find the\nconfig loader',
      model: 'claude-haiku-5-5',
      startTime: NOW - 125_000,
      tokenCount: 50_000,
      contextWindowSize: 200_000,
    })

    expect(seen.isHidden).toBe(false)
    expect(strip(seen.body)).toBe(
      '🤖 researcher (Explore)  ● running  🧩 haiku-5-5  ⏱️ 2m5s  🧠 50k 25%\n' +
        '   📝 find the config loader',
    )
  })

  test(`${surface}: without a name, model or window it falls back to type and tokens`, async ($, on) => {
    const seen = await draw($, on, surface, { tokenCount: 12_345, description: '' })

    expect(strip(seen.body)).toBe('🤖 Explore  ● running  ⏱️ 0s  🧠 12.3k')
  })

  test(`${surface}: a waiting agent shows its status`, async ($, on) => {
    const seen = await draw($, on, surface, { status: 'waiting' })

    expect(strip(seen.body)).toContain('◐ waiting')
  })

  test(`${surface}: an agent that is not running is hidden`, async ($, on) => {
    const seen = await draw($, on, surface, { status: 'completed', taskStatus: 'completed' })

    expect(seen.isHidden).toBe(true)
  })
}
