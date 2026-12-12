// SPDX-License-Identifier: MIT
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { suggestions } from '../feature/browser_core/src/main/ets/viapad/Suggestions.ets'

test('地址建议按窗口分区，排除自身、空白页和重复书签，优先切换到已有标签', () => {
  const tabs = [
    { id:'a', title:'Dev', url:'https://dev.site/', isIncognito:false },
    { id:'b', title:'Dev 2', url:'https://docs.site/', isIncognito:false },
    { id:'c', title:'Dev 3', url:'https://private.site/', isIncognito:true },
    { id:'d', title:'Dev 4', url:'', isIncognito:false }
  ]
  const marks = [tabs[1], {title:'书签', url:'https://dev.org/'}]
  assert.deepEqual(suggestions(' DEV ', tabs[0], tabs, marks).map(x => x.url), ['https://docs.site/','https://dev.org/'])
  assert.equal(suggestions('dev', tabs[0], tabs, marks)[0].tabId, 'b')
  assert.deepEqual(suggestions('dev', tabs[2], tabs, marks).map(x => x.tabId), ['', ''])
  assert.deepEqual(suggestions('  ', tabs[0], tabs, marks), [])
  assert.equal(suggestions('书签', tabs[0], tabs, marks)[0].url, 'https://dev.org/')
  assert.equal(suggestions('a', tabs[0], [], Array.from({length:10}, (_, i) => ({
    title:'a', url:'https://a.com/' + i
  }))).length, 6)
})
