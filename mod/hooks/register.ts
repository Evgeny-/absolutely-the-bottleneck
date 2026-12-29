import type { Register } from 'claude-code'

export const register: Register = (on) => {
  // Fires after each turn and whenever a limit moves by a whole percent.
  on('session.measure', async ($, e, next) => {
    const home = await $.env.get('HOME')
    if (home && e.rateLimits.length > 0) {
      const data = { savedAt: Date.now(), limits: e.rateLimits }
      await $.fs.write(`${home}/.claude/menu-bar-limits.json`, JSON.stringify(data))
    }
    return next(e)
  })
}
