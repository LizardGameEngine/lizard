// The browser side of dragging a numeric Inspector input. Bend supplies the activation distance,
// values, and edits. Pointer lock supplies relative movement once a drag is underway.
//
// Limits now:
// - Mouse only. When the browser denies pointer lock, dragging falls back to pointer capture
//   and is limited by the screen edges.

import Number from '../workspace/number.bend';
import Work from '../workspace/view.bend';

export function installNumberDrag(work, change, restore) {
  let drag = null;
  let pendingLock = null;

  const onTarget = (gesture) => gesture.input.isConnected && !gesture.input.disabled &&
    Work.inspector_drag_key(work.state) === gesture.key;
  const hasLock = (gesture) => document.pointerLockElement === gesture.input;

  function finish() {
    const gesture = drag;
    drag = null;
    if (!gesture?.origin) return;
    document.body.removeAttribute('data-inspector-number-drag');
    if (gesture.input.dataset.inspectorAngle !== undefined) gesture.input.value = gesture.input.defaultValue;
    if (hasLock(gesture)) document.exitPointerLock();
    if (gesture.input.hasPointerCapture(gesture.pointer)) gesture.input.releasePointerCapture(gesture.pointer);
  }

  function cancelDrag() {
    const gesture = drag;
    finish();
    if (!onTarget(gesture)) return;
    if (gesture.exclusive && work.state === gesture.lastState) restore(gesture.origin);
    else change(gesture.input, gesture.value, gesture.origin);
  }

  function lockFailed(gesture) {
    if (pendingLock !== gesture) return;
    pendingLock = null;
    if (drag === gesture && !gesture.input.hasPointerCapture(gesture.pointer)) finish();
  }

  function requestLock(gesture) {
    const { input } = gesture;
    if (pendingLock || document.pointerLockElement || !input.requestPointerLock) return;
    pendingLock = gesture;
    try {
      // Browsers return a promise or report the result only through document events.
      input.requestPointerLock()?.catch(() => lockFailed(gesture));
    } catch {
      lockFailed(gesture);
    }
  }

  document.addEventListener('pointerlockchange', () => {
    if (pendingLock && hasLock(pendingLock)) {
      const gesture = pendingLock;
      pendingLock = null;
      if (drag !== gesture) {
        // The button may have been released before the lock arrived.
        document.exitPointerLock();
      } else if (onTarget(gesture)) gesture.locked = true;
      else finish();
      return;
    }
    // The browser can consume Escape itself and notify us only of the unlock.
    if (drag?.locked && !hasLock(drag)) cancelDrag();
  });
  document.addEventListener('pointerlockerror', () => { if (pendingLock) lockFailed(pendingLock); });

  function move(gesture, x) {
    const { input } = gesture;
    const value = Number.dragged(gesture.value, input.step, input.dataset.inspectorWhole === 'true',
      gesture.x, x, input.dataset.inspectorMin ?? input.min, input.max);
    if (!value || value === gesture.sent) return;
    if (work.state !== gesture.lastState) gesture.exclusive = false;
    change(input, value, gesture.origin);
    if (input.dataset.inspectorAngle !== undefined) input.value = Number.drag_label(value, input.dataset.inspectorAngle);
    gesture.lastState = work.state;
    gesture.sent = value;
  }

  document.addEventListener('pointerdown', (event) => {
    const input = event.target;
    if (drag || !event.isPrimary || event.pointerType !== 'mouse' || event.button !== 0 ||
        !input.matches?.('input[data-inspector-number]') || input.disabled || input.readOnly) return;
    const key = Work.inspector_drag_key(work.state);
    if (!key) return;
    drag = { input, key, pointer: event.pointerId, x: event.clientX };
  }, true);

  document.addEventListener('pointermove', (event) => {
    if (!drag || event.pointerId !== drag.pointer || drag.locked || hasLock(drag)) return;
    if (!(event.buttons & 1) || !onTarget(drag)) { finish(); return; }
    drag.position = event.clientX;
    if (!drag.origin) {
      if (!Number.dragging(drag.x, event.clientX)) return;
      const { input } = drag;
      // Commit any typed value through the field's normal blur before taking the drag baseline.
      input.blur();
      if (!onTarget(drag)) { finish(); return; }
      drag.value = input.dataset.inspectorNumber;
      drag.sent = drag.value;
      drag.origin = work.state;
      drag.lastState = work.state;
      drag.exclusive = true;
      input.setPointerCapture(drag.pointer);
      document.body.setAttribute('data-inspector-number-drag', '');
      requestLock(drag);
    }
    if (!drag) return;
    event.preventDefault();
    move(drag, drag.position);
  }, true);

  document.addEventListener('mousemove', (event) => {
    if (!drag?.locked || !hasLock(drag)) return;
    if (!(event.buttons & 1) || !onTarget(drag)) { finish(); return; }
    drag.position += event.movementX;
    move(drag, drag.position);
  }, true);

  document.addEventListener('pointerup', (event) => {
    if (!drag || event.pointerId !== drag.pointer) return;
    if (drag.locked && !hasLock(drag)) { cancelDrag(); return; }
    if (drag.origin && !hasLock(drag) && onTarget(drag)) move(drag, event.clientX);
    finish();
  }, true);
  document.addEventListener('mouseup', (event) => {
    if (drag?.locked && event.button === 0 && hasLock(drag)) finish();
  }, true);

  const lost = (event) => { if (event.pointerId === drag?.pointer) finish(); };
  document.addEventListener('pointercancel', lost, true);
  document.addEventListener('lostpointercapture', (event) => {
    if (drag && pendingLock !== drag && !hasLock(drag)) lost(event);
  }, true);
  window.addEventListener('blur', finish);

  return {
    cancel(key) {
      if (!drag?.origin || Work.inspector_key(key) !== 'cancel') return false;
      cancelDrag();
      return true;
    },
  };
}
