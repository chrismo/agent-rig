import { test } from 'node:test';
import assert from 'node:assert/strict';
const { default: rexPane } = await import('./extensions/rex-pane.ts');

function setup({ sessionName, mode = 'tui', rexBlock = 'block:b1' } = {}) {
  const handlers = new Map();
  const calls = [];
  const pi = {
    on: (event, handler) => handlers.set(event, handler),
    exec: async (cmd, args, options) => { calls.push([cmd, args, options.cwd]); return { code: 0, stdout: '', stderr: '' }; },
    getSessionName: () => sessionName,
  };
  const ctx = { cwd: '/Users/x/modev/agent-rig', mode };
  const saved = process.env.REX_BLOCK;
  if (rexBlock) process.env.REX_BLOCK = rexBlock; else delete process.env.REX_BLOCK;
  rexPane(pi);
  const fire = async (event, payload = {}) => {
    try { await handlers.get(event)(payload, ctx); }
    finally { if (saved === undefined) delete process.env.REX_BLOCK; else process.env.REX_BLOCK = saved; }
  };
  return { calls, fire };
}

test('session start names the pane after the session name', async () => {
  const { calls, fire } = setup({ sessionName: 'refactor auth' });
  await fire('session_start');
  assert.deepEqual(calls, [['rex-pane-name', ['refactor auth'], '/Users/x/modev/agent-rig']]);
});

test('an unnamed session passes no name, so rex-pane-name uses the cwd', async () => {
  const { calls, fire } = setup({ sessionName: undefined });
  await fire('session_start');
  assert.deepEqual(calls, [['rex-pane-name', [''], '/Users/x/modev/agent-rig']]);
});

test('/name renames the pane, and clearing it falls back to the cwd', async () => {
  const { calls, fire } = setup({ sessionName: 'stale' });
  await fire('session_info_changed', { name: 'new name' });
  await fire('session_info_changed', { name: undefined });
  assert.deepEqual(calls.map(c => c[1]), [['new name'], ['']]);
});

test('outside Rex nothing runs', async () => {
  const { calls, fire } = setup({ sessionName: 'x', rexBlock: null });
  await fire('session_start');
  assert.deepEqual(calls, []);
});

test('print mode leaves the tab alone', async () => {
  const { calls, fire } = setup({ sessionName: 'x', mode: 'print' });
  await fire('session_start');
  assert.deepEqual(calls, []);
});

test('quitting pi hands the pane back to the cwd', async () => {
  const { calls, fire } = setup({ sessionName: 'refactor auth' });
  await fire('session_shutdown', { reason: 'quit' });
  assert.deepEqual(calls, [['rex-pane-name', [''], '/Users/x/modev/agent-rig']]);
});

test('switching sessions leaves the relabel to the next session_start', async () => {
  const { calls, fire } = setup({ sessionName: 'refactor auth' });
  for (const reason of ['new', 'resume', 'fork', 'reload']) await fire('session_shutdown', { reason });
  assert.deepEqual(calls, []);
});
