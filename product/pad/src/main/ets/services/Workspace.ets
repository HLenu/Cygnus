// SPDX-License-Identifier: MIT
// All dimensions are in vp. A docked sidebar takes space from the page. A drawer does not.
export class Workspace {
  width: number
  height: number
  docked: boolean
  inset: number
  rail: number
  page: number
  toolbar: number

  constructor(width: number, height: number, pinned: boolean, immersive: boolean = false) {
    this.width = width
    this.height = height
    this.docked = width >= 840 && pinned && !immersive
    this.inset = width < 540 || height < 420 ? 8 : 12
    this.rail = width >= 840 ? Math.min(328, Math.max(224, Math.round(width * 0.24))) :
      Math.max(0, Math.min(322, width - 36))
    this.page = width - (this.docked ? this.rail : 0)
    this.toolbar = Math.max(0, Math.min(this.page - this.inset * 2, 760, Math.max(560, Math.round(this.page * 0.66))))
  }
}

// ArkWeb reports absolute scroll positions in vp. Use separate thresholds so
// small corrections while reading don't continually bring the toolbar back.
export class ReadingScroll {
  private pivot: number | undefined = undefined

  start(offset: number): void {
    if (this.pivot === undefined) this.pivot = Math.max(0, offset)
  }

  reset(): void {
    this.pivot = undefined
  }

  hidden(offset: number, wasHidden: boolean): boolean {
    if (this.pivot === undefined || !Number.isFinite(offset)) return wasHidden
    const y: number = Math.max(0, offset)
    if (y <= 8) {
      this.pivot = y
      return false
    }
    if (wasHidden) {
      this.pivot = Math.max(this.pivot, y)
      if (this.pivot - y < 18) return true
    } else {
      this.pivot = Math.min(this.pivot, y)
      if (y < 72 || y - this.pivot < 48) return false
    }
    this.pivot = y
    return !wasHidden
  }
}

// Closing a tab should keep the current browsing mode whenever a neighbour in that mode exists.
export function nextTabIndex(modes: boolean[], closedIndex: number, wasPrivate: boolean): number {
  for (let distance: number = 0; distance < modes.length; distance++) {
    const right: number = closedIndex + distance
    const left: number = closedIndex - 1 - distance
    if (right < modes.length && modes[right] === wasPrivate) return right
    if (left >= 0 && modes[left] === wasPrivate) return left
  }
  return Math.min(closedIndex, modes.length - 1)
}
