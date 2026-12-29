import { expect, test } from 'claude-code/testing'

const measure = {
  context: { window: 200000 },
  changed: ['rateLimits'],
} as const

test('saves the limits a session sees', async ($, on) => {
  const written: { path: string; text?: string }[] = []
  on('env.get', () => ({ value: '/home/me' }))
  on('fs.write', (_, e) => {
    written.push(e as never)
    return { value: undefined }
  })
  on('session.measure', (_, e) => ({ changed: e.changed }))

  const limits = [{ kind: 'five_hour', percentUsed: 10, resetsAt: '2026-12-29T14:00:00Z' }]
  await $.session.measure({ ...measure, rateLimits: limits } as never)
  await $.session.measure({ ...measure, rateLimits: [] } as never)

  expect(written.length).toBe(1)
  expect(written[0]?.path).toBe('/home/me/.claude/menu-bar-limits.json')
  expect(JSON.parse(written[0]?.text ?? '{}').limits).toEqual(limits)
})
