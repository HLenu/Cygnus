// SPDX-License-Identifier: MIT
import test from 'node:test'
import assert from 'node:assert/strict'
import { Workspace, ReadingScroll, nextTabIndex } from '../product/pad/src/main/ets/services/Workspace.ets'

test('沉浸时让出整个窗口，退出时恢复之前的侧栏偏好，窄窗仍为抽屉', () => {
  for (const pinned of [true, false]) {
    for (const width of [320, 839, 840, 1280, 1920]) {
      const initial = new Workspace(width, 800, pinned)
      const reading = new Workspace(width, 860, pinned, true)
      assert.equal(reading.docked, false)
      assert.equal(reading.page, width)
      assert.equal(new Workspace(width, 800, pinned, false).docked, pinned && width >= 840)
      assert.equal(new Workspace(width, 800, pinned, false).page, initial.page)
    }
  }
})

test('向下阅读收起工具栏，轻微抖动不触发，往回读或到达页首立即恢复', () => {
  const scroll = new ReadingScroll()
  scroll.start(0)
  assert.equal(scroll.hidden(65, false), false)
  assert.equal(scroll.hidden(72, false), true)
  assert.equal(scroll.hidden(120, true), true)
  assert.equal(scroll.hidden(105, true), true)
  assert.equal(scroll.hidden(102, true), false)
  assert.equal(scroll.hidden(145, false), false)
  assert.equal(scroll.hidden(151, false), true)
  assert.equal(scroll.hidden(-2, true), false)
})

test('未触摸的网页跳转及手动恢复后的惯性滚动不会把地址栏藏起来', () => {
  const scroll = new ReadingScroll()
  assert.equal(scroll.hidden(1000, false), false)
  scroll.start(1000)
  assert.equal(scroll.hidden(1020, false), false)
  scroll.start(1020)
  assert.equal(scroll.hidden(1049, false), true)
  scroll.reset()
  assert.equal(scroll.hidden(1400, false), false)
  scroll.start(1400)
  assert.equal(scroll.hidden(1410, false), false)
  assert.equal(scroll.hidden(1200, false), false)
  assert.equal(scroll.hidden(1250, false), true)
})

test('平板宽窗口的侧栏与网页并排，收起后浏览区占满可用宽度', () => {
  for (const width of [840, 1024, 1152, 1280, 1400, 1920]) {
    const open = new Workspace(width, 920, true)
    const closed = new Workspace(width, 920, false)
    assert.ok(open.docked)
    assert.ok(open.rail >= 224 && open.rail <= 328)
    assert.equal(open.page + open.rail, width)
    assert.ok(open.page >= 616)
    assert.equal(closed.docked, false)
    assert.equal(closed.page, width)
  }
})

test('分屏用抽屉，悬浮栏不会越过网页边缘，键盘避让不改变侧栏模式', () => {
  for (let width = 280; width <= 2048; width += 1) {
    for (const pinned of [true, false]) {
      const normal = new Workspace(width, 920, pinned)
      const keyboard = new Workspace(width, 340, pinned)
      assert.equal(keyboard.docked, normal.docked)
      assert.equal(keyboard.page, normal.page)
      for (const space of [normal, keyboard]) {
        if (width < 840) {
          assert.equal(space.docked, false)
          assert.equal(space.page, width)
          assert.ok(space.rail <= width - 36)
        }
        assert.ok(space.toolbar + 2 * space.inset <= space.page)
        assert.ok(space.toolbar >= 256 && space.toolbar <= 760)
      }
    }
  }
})

test('关闭标签后优先同模式的相邻页，最后一页按现有标签回退', () => {
  assert.equal(nextTabIndex([false, true, false], 1, false), 0)
  assert.equal(nextTabIndex([true, false, true], 1, true), 0)
  assert.equal(nextTabIndex([false, false], 1, false), 1)
  assert.equal(nextTabIndex([true, false, false, true], 2, true), 3)
  assert.equal(nextTabIndex([true, false, false], 3, true), 0)
  assert.equal(nextTabIndex([false], 1, true), 0)
  assert.equal(nextTabIndex([], 0, false), -1)
})
