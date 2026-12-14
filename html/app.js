(() => {
  const app = document.getElementById('app');
  const viewList = document.getElementById('view-list');
  const viewEdit = document.getElementById('view-edit');
  const freecamHelp = document.getElementById('freecam-help');
  const freecamJumpMeta = document.getElementById('freecam-jump-meta');
  const freecamJumpCounter = document.getElementById('freecam-jump-counter');
  const freecamJumpCtrl = document.getElementById('freecam-jump-ctrl');
  const playbackStatus = document.getElementById('playback-status');
  const playbackPreviewMeta = document.getElementById('playback-preview-meta');
  const playbackSkipHint = document.getElementById('playback-skip-hint');
  const previewCounter = document.getElementById('preview-counter');
  const previewPhase = document.getElementById('preview-phase');

  const pathListEl = document.getElementById('path-list');
  const pathListEmpty = document.getElementById('path-list-empty');
  const pointsHeader = document.getElementById('points-header');
  const pointsListEl = document.getElementById('points-list');
  const pointsEmpty = document.getElementById('points-empty');
  const pointsBadge = document.getElementById('points-badge');
  const pointsPagination = document.getElementById('points-pagination');
  const pageInfo = document.getElementById('page-info');
  const btnPagePrev = document.getElementById('btn-page-prev');
  const btnPageNext = document.getElementById('btn-page-next');

  const POINTS_PER_PAGE = 10;
  let currentPage = 1;
  let pendingPage = 1;

  const fieldName = document.getElementById('field-name');
  const fieldLabel = document.getElementById('field-label');
  const fieldTotal = document.getElementById('field-total');
  const fieldReturn = document.getElementById('field-return');
  const fieldStartMode = document.getElementById('field-start-mode');
  const fieldReturnMode = document.getElementById('field-return-mode');
  const fieldReturnFade = document.getElementById('field-return-fade');
  const fieldReturnLoopTransition = document.getElementById('field-return-loop-transition');
  const fieldReturnLoopHold = document.getElementById('field-return-loop-hold');
  const returnLoopFields = document.getElementById('return-loop-fields');
  const startModeNote = document.getElementById('start-mode-note');
  const panelPoints = document.getElementById('panel-points');
  const panelAdvanced = document.getElementById('panel-advanced');
  const btnAdvancedToggle = document.getElementById('btn-advanced-toggle');

  let paths = [];
  let draft = null;
  let rightView = 'points'; // 'points' | 'advanced'
  let defaults = {
    returnDuration: 1000,
    startMode: 'default',
    returnMode: 'direct',
    returnFade: false,
    returnLoopTransition: 3000,
    returnLoopHold: 0,
    transition: 3000,
    fov: 50,
  };

  const btnSave = document.getElementById('btn-save');

  function post(name, data = {}) {
    return fetch(`https://gk_campath/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    }).then((res) => res.json()).catch(() => ({ ok: false }));
  }

  let currentView = null;

  function showApp(show) {
    app.classList.toggle('hidden', !show);
  }

  function showView(view) {
    currentView = view;
    showApp(true);
    viewList.classList.remove('panel-concealed');
    viewEdit.classList.remove('panel-concealed');
    viewList.classList.toggle('hidden', view !== 'list');
    viewEdit.classList.toggle('hidden', view !== 'edit');
  }

  function updateFreecamJumpUi(payload) {
    const total = Number(payload?.total) || 0;
    const index = Number(payload?.index) || 0;
    const hasPoints = total > 0;
    if (freecamJumpCtrl) {
      freecamJumpCtrl.classList.toggle('is-disabled', !hasPoints);
    }
    if (freecamJumpMeta) {
      freecamJumpMeta.classList.toggle('hidden', !(hasPoints && index > 0));
    }
    if (freecamJumpCounter) {
      freecamJumpCounter.textContent = `${Math.max(0, index)} / ${total}`;
    }
  }

  function hideAll() {
    currentView = null;
    showApp(false);
    viewList.classList.remove('panel-concealed');
    viewEdit.classList.remove('panel-concealed');
    viewList.classList.add('hidden');
    viewEdit.classList.add('hidden');
  }

  function fmtCoord(n) {
    const v = Number(n);
    if (Number.isNaN(v)) return '0.0';
    return v.toFixed(1);
  }

  function renderPathList() {
    pathListEl.innerHTML = '';
    const empty = !paths || paths.length === 0;
    pathListEmpty.classList.toggle('hidden', !empty);
    pathListEl.classList.toggle('hidden', empty);

    (paths || []).forEach((path) => {
      const item = document.createElement('div');
      item.className = 'path-item';
      item.innerHTML = `
        <div class="path-meta">
          <div class="name">${escapeHtml(path.label || path.name)}</div>
          <div class="sub">${escapeHtml(path.name)} · ${(path.points || []).length} ポイント · ${path.totalDuration || 0} ms</div>
        </div>
        <div class="row-actions">
          <button type="button" class="edit" title="編集">✎</button>
          <button type="button" class="del" title="削除">🗑</button>
        </div>
      `;
      item.querySelector('.path-meta').addEventListener('click', () => {
        post('editPath', { id: path.id, name: path.name });
      });
      item.querySelector('.edit').addEventListener('click', (e) => {
        e.stopPropagation();
        post('editPath', { id: path.id, name: path.name });
      });
      item.querySelector('.del').addEventListener('click', (e) => {
        e.stopPropagation();
        if (confirm(`パス「${path.name}」を削除しますか？`)) {
          post('deletePath', { id: path.id, name: path.name });
        }
      });
      pathListEl.appendChild(item);
    });
  }

  function escapeHtml(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function isStartAtFirstFade() {
    return (fieldStartMode?.value || draft?.startMode || 'default') === 'at_first_fade';
  }

  function calcActualDuration(points, extras = {}) {
    const startAtFirst = (extras.startMode || 'default') === 'at_first_fade';
    let total = (points || []).reduce((sum, point, index) => {
      const transition = startAtFirst && index === 0 ? 0 : (Number(point.transition) || 0);
      return sum + transition + (Number(point.hold) || 0);
    }, 0);
    if ((extras.returnMode || 'direct') === 'via_first') {
      total += (Number(extras.returnLoopTransition) || 0) + (Number(extras.returnLoopHold) || 0);
    }
    return total;
  }

  function syncReturnModeUi() {
    const mode = fieldReturnMode?.value || 'direct';
    if (returnLoopFields) {
      returnLoopFields.classList.toggle('hidden', mode !== 'via_first');
    }
  }

  function syncStartModeUi() {
    if (startModeNote) {
      startModeNote.classList.toggle('is-muted', !isStartAtFirstFade());
      startModeNote.style.display = isStartAtFirstFade() ? '' : 'none';
    }
  }

  function setRightView(view) {
    rightView = view === 'advanced' ? 'advanced' : 'points';
    if (panelPoints) panelPoints.classList.toggle('hidden', rightView !== 'points');
    if (panelAdvanced) panelAdvanced.classList.toggle('hidden', rightView !== 'advanced');
    if (btnAdvancedToggle) {
      btnAdvancedToggle.textContent = rightView === 'advanced' ? '戻る' : '詳細設定';
    }
    if (rightView === 'points' && draft) {
      renderPoints();
    }
  }

  function syncSaveButton() {
    if (!btnSave) return;
    const hasPoints = (draft?.points?.length || 0) > 0;
    btnSave.disabled = !hasPoints;
    btnSave.title = hasPoints ? '' : 'ポイントを1つ以上追加してください';
  }

  function refreshTotalDuration() {
    const total = calcActualDuration(draft?.points || [], {
      startMode: fieldStartMode?.value || draft?.startMode || 'default',
      returnMode: fieldReturnMode?.value || draft?.returnMode || 'direct',
      returnLoopTransition: fieldReturnLoopTransition?.value ?? draft?.returnLoopTransition,
      returnLoopHold: fieldReturnLoopHold?.value ?? draft?.returnLoopHold,
    });
    fieldTotal.value = total;
    if (draft) draft.totalDuration = total;
    syncSaveButton();
    return total;
  }

  function distributeTransitions(points, moveTotal) {
    const list = points || [];
    const count = list.length;
    if (count === 0) return list;
    const startAtFirst = isStartAtFirstFade();
    const activeIndexes = [];
    for (let i = 0; i < count; i += 1) {
      if (!(startAtFirst && i === 0)) activeIndexes.push(i);
    }
    if (activeIndexes.length === 0) {
      return list.map((point) => ({ ...point, transition: 0 }));
    }
    const total = Math.max(0, Math.floor(Number(moveTotal) || 0));
    const base = Math.floor(total / activeIndexes.length);
    const remainder = total - base * activeIndexes.length;
    return list.map((point, index) => {
      if (startAtFirst && index === 0) {
        return { ...point, transition: 0 };
      }
      const activePos = activeIndexes.indexOf(index);
      const transition = activePos === activeIndexes.length - 1 ? base + remainder : base;
      return { ...point, transition };
    });
  }

  function setCustomModalOpen(open) {
    const modal = document.getElementById('total-custom-modal');
    if (!modal) return;
    modal.classList.toggle('hidden', !open);
    if (open) {
      const input = document.getElementById('field-total-custom');
      const points = draft?.points || [];
      const startAtFirst = isStartAtFirstFade();
      const moveSum = points.reduce((sum, point, index) => {
        if (startAtFirst && index === 0) return sum;
        return sum + (Number(point.transition) || 0);
      }, 0);
      if (input) {
        input.value = moveSum > 0 ? moveSum : (Number(fieldTotal.value) || 0);
        setTimeout(() => {
          input.focus();
          input.select();
        }, 0);
      }
    }
  }

  function getDraftFromForm() {
    refreshTotalDuration();
    return {
      id: draft?.id ?? null,
      name: fieldName.value.trim(),
      label: fieldLabel.value.trim(),
      totalDuration: Number(fieldTotal.value) || 0,
      returnDuration: Number(fieldReturn.value) || 0,
      startMode: fieldStartMode?.value === 'at_first_fade' ? 'at_first_fade' : 'default',
      returnMode: fieldReturnMode?.value === 'via_first' ? 'via_first' : 'direct',
      returnFade: !!(fieldReturnFade && fieldReturnFade.checked),
      returnLoopTransition: Number(fieldReturnLoopTransition?.value) || 0,
      returnLoopHold: Number(fieldReturnLoopHold?.value) || 0,
      points: (draft?.points || []).map((p) => ({ ...p })),
    };
  }

  function syncDraftToClient() {
    if (!draft) return;
    const payload = getDraftFromForm();
    draft = payload;
    post('updateDraft', payload);
  }

  function renderPoints() {
    const points = draft?.points || [];
    const empty = points.length === 0;
    const totalPages = Math.max(1, Math.ceil(points.length / POINTS_PER_PAGE));
    if (currentPage > totalPages) currentPage = totalPages;
    if (currentPage < 1) currentPage = 1;

    pointsEmpty.classList.toggle('hidden', !empty);
    pointsListEl.classList.toggle('hidden', empty);
    if (pointsHeader) pointsHeader.classList.toggle('hidden', empty);
    pointsBadge.textContent = String(points.length);

    if (pointsPagination) {
      pointsPagination.classList.remove('hidden');
      pointsPagination.classList.toggle('is-idle', totalPages <= 1);
      if (pageInfo) pageInfo.textContent = `${currentPage} / ${totalPages}`;
      if (btnPagePrev) btnPagePrev.disabled = currentPage <= 1 || totalPages <= 1;
      if (btnPageNext) btnPageNext.disabled = currentPage >= totalPages || totalPages <= 1;
    }

    const start = (currentPage - 1) * POINTS_PER_PAGE;
    const visiblePoints = points.slice(start, start + POINTS_PER_PAGE);

    pointsListEl.innerHTML = '';
    visiblePoints.forEach((point, localIndex) => {
      const index = start + localIndex;
      const isFirst = index === 0;
      const isLast = index === points.length - 1;
      const transitionDisabled = isFirst && isStartAtFirstFade();
      const row = document.createElement('div');
      row.className = 'point-item';
      row.dataset.index = String(index);
      row.innerHTML = `
        <div class="reorder-btns">
          <button type="button" class="move-up" title="上へ移動" ${isFirst ? 'disabled' : ''}>▲</button>
          <button type="button" class="move-down" title="下へ移動" ${isLast ? 'disabled' : ''}>▼</button>
        </div>
        <span class="point-index">${index + 1}</span>
        <div class="point-coords">${fmtCoord(point.x)}, ${fmtCoord(point.y)}, ${fmtCoord(point.z)}</div>
        <div class="point-transition-wrap">
          <input class="point-transition" type="number" min="0" step="100" value="${Number(point.transition) || 0}" ${transitionDisabled ? 'disabled' : ''} />
          <span class="unit">ms</span>
        </div>
        <div class="point-transition-wrap">
          <input class="point-transition point-hold" type="number" min="0" step="100" value="${Number(point.hold) || 0}" />
          <span class="unit">ms</span>
        </div>
        <div class="row-actions">
          <button type="button" class="edit" title="位置を再設定">✎</button>
          <button type="button" class="del" title="削除">🗑</button>
        </div>
      `;

      row.querySelector('.move-up').addEventListener('click', () => {
        if (index <= 0) return;
        const target = index - 1;
        [draft.points[target], draft.points[index]] = [draft.points[index], draft.points[target]];
        renderPoints();
        syncDraftToClient();
      });

      row.querySelector('.move-down').addEventListener('click', () => {
        if (index >= draft.points.length - 1) return;
        const target = index + 1;
        [draft.points[target], draft.points[index]] = [draft.points[index], draft.points[target]];
        renderPoints();
        syncDraftToClient();
      });

      const transitionInput = row.querySelector('.point-transition:not(.point-hold)');
      if (!transitionDisabled) {
        transitionInput.addEventListener('input', (e) => {
          draft.points[index].transition = Number(e.target.value) || 0;
          refreshTotalDuration();
        });
        transitionInput.addEventListener('change', () => {
          syncDraftToClient();
        });
      }

      const holdInput = row.querySelector('.point-hold');
      holdInput.addEventListener('input', (e) => {
        draft.points[index].hold = Math.max(0, Number(e.target.value) || 0);
        refreshTotalDuration();
      });
      holdInput.addEventListener('change', () => {
        syncDraftToClient();
      });

      row.querySelector('.edit').addEventListener('click', () => {
        pendingPage = currentPage;
        syncDraftToClient();
        post('addPoint', { index: index + 1 });
      });

      row.querySelector('.del').addEventListener('click', () => {
        draft.points.splice(index, 1);
        renderPoints();
        syncDraftToClient();
      });

      pointsListEl.appendChild(row);
    });

    refreshTotalDuration();
  }

  function openEdit(path) {
    draft = {
      id: path?.id ?? null,
      name: path?.name || '',
      label: path?.label || '',
      totalDuration: path?.totalDuration ?? 0,
      returnDuration: path?.returnDuration ?? defaults.returnDuration,
      startMode: path?.startMode === 'at_first_fade' ? 'at_first_fade' : 'default',
      returnMode: path?.returnMode === 'via_first' ? 'via_first' : 'direct',
      returnFade: path?.returnFade === true,
      returnLoopTransition: path?.returnLoopTransition ?? defaults.returnLoopTransition ?? defaults.transition,
      returnLoopHold: path?.returnLoopHold ?? defaults.returnLoopHold ?? 0,
      points: Array.isArray(path?.points) ? path.points.map((p) => ({ ...p })) : [],
    };
    fieldName.value = draft.name;
    fieldLabel.value = draft.label;
    fieldReturn.value = draft.returnDuration;
    if (fieldStartMode) fieldStartMode.value = draft.startMode;
    if (fieldReturnMode) fieldReturnMode.value = draft.returnMode;
    if (fieldReturnFade) fieldReturnFade.checked = draft.returnFade;
    if (fieldReturnLoopTransition) fieldReturnLoopTransition.value = draft.returnLoopTransition;
    if (fieldReturnLoopHold) fieldReturnLoopHold.value = draft.returnLoopHold;
    syncStartModeUi();
    syncReturnModeUi();
    refreshTotalDuration();
    document.getElementById('edit-title').textContent = draft.id ? 'カメラパス編集' : '新規カメラパス';
    const totalPages = Math.max(1, Math.ceil(draft.points.length / POINTS_PER_PAGE));
    if (pendingPage === null) {
      currentPage = totalPages;
    } else {
      currentPage = Math.min(Math.max(1, pendingPage), totalPages);
    }
    pendingPage = 1;
    setCustomModalOpen(false);
    setRightView('points');
    showView('edit');
    renderPoints();
    syncSaveButton();
  }

  function openList(list) {
    if (Array.isArray(list)) paths = list;
    draft = null;
    setCustomModalOpen(false);
    setRightView('points');
    showView('list');
    renderPathList();
  }

  // Buttons
  if (btnPagePrev) {
    btnPagePrev.addEventListener('click', () => {
      if (currentPage > 1) {
        currentPage -= 1;
        renderPoints();
      }
    });
  }
  if (btnPageNext) {
    btnPageNext.addEventListener('click', () => {
      const totalPages = Math.max(1, Math.ceil((draft?.points?.length || 0) / POINTS_PER_PAGE));
      if (currentPage < totalPages) {
        currentPage += 1;
        renderPoints();
      }
    });
  }
  document.getElementById('btn-close-list').addEventListener('click', () => post('close'));
  document.getElementById('btn-list-cancel').addEventListener('click', () => post('close'));
  document.getElementById('btn-close-edit').addEventListener('click', () => post('close'));
  document.getElementById('btn-edit-cancel').addEventListener('click', () => post('backToList'));
  document.getElementById('btn-create').addEventListener('click', () => post('createPath'));
  document.getElementById('btn-total-custom').addEventListener('click', () => {
    setCustomModalOpen(true);
  });
  if (btnAdvancedToggle) {
    btnAdvancedToggle.addEventListener('click', () => {
      setRightView(rightView === 'advanced' ? 'points' : 'advanced');
      syncDraftToClient();
    });
  }
  document.getElementById('btn-total-custom-cancel').addEventListener('click', () => {
    setCustomModalOpen(false);
  });
  document.getElementById('total-custom-modal').addEventListener('click', (e) => {
    if (e.target && e.target.id === 'total-custom-modal') {
      setCustomModalOpen(false);
    }
  });
  document.getElementById('btn-total-custom-apply').addEventListener('click', () => {
    if (!draft) return;
    const points = draft.points || [];
    if (points.length === 0) {
      setCustomModalOpen(false);
      return;
    }
    const customInput = document.getElementById('field-total-custom');
    const moveTotal = Math.max(0, Math.floor(Number(customInput?.value) || 0));
    draft.points = distributeTransitions(points, moveTotal);
    setCustomModalOpen(false);
    renderPoints();
    syncDraftToClient();
  });
  document.getElementById('btn-add-point').addEventListener('click', () => {
    pendingPage = null;
    syncDraftToClient();
    post('addPoint', {});
  });
  document.getElementById('btn-add-point-empty').addEventListener('click', () => {
    pendingPage = 1;
    syncDraftToClient();
    post('addPoint', {});
  });
  document.getElementById('btn-preview').addEventListener('click', () => {
    pendingPage = currentPage;
    const payload = getDraftFromForm();
    draft = payload;
    post('preview', payload);
  });
  btnSave.addEventListener('click', () => {
    pendingPage = currentPage;
    const payload = getDraftFromForm();
    if (!payload.name) {
      fieldName.focus();
      return;
    }
    if (!payload.points || payload.points.length < 1) {
      syncSaveButton();
      return;
    }
    draft = payload;
    post('savePath', payload);
  });
  [fieldName, fieldLabel, fieldReturn].forEach((el) => {
    el.addEventListener('change', syncDraftToClient);
  });

  if (fieldStartMode) {
    fieldStartMode.addEventListener('change', () => {
      syncStartModeUi();
      refreshTotalDuration();
      if (rightView === 'points') renderPoints();
      syncDraftToClient();
    });
  }
  if (fieldReturnMode) {
    fieldReturnMode.addEventListener('change', () => {
      syncReturnModeUi();
      refreshTotalDuration();
      syncDraftToClient();
    });
  }
  if (fieldReturnFade) {
    fieldReturnFade.addEventListener('change', syncDraftToClient);
  }
  [fieldReturnLoopTransition, fieldReturnLoopHold].forEach((el) => {
    if (!el) return;
    el.addEventListener('input', refreshTotalDuration);
    el.addEventListener('change', syncDraftToClient);
  });

  const focusHint = document.getElementById('focus-hint');
  const focusHintText = document.getElementById('focus-hint-text');

  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && !freecamHelp.classList.contains('hidden')) {
      return;
    }
    const customModal = document.getElementById('total-custom-modal');
    if (e.key === 'Escape' && customModal && !customModal.classList.contains('hidden')) {
      setCustomModalOpen(false);
      return;
    }
    if (e.key === 'Escape' && !app.classList.contains('hidden')) {
      post('close');
      return;
    }
    if (e.code === 'KeyC' && !e.repeat && !app.classList.contains('hidden')) {
      const tag = document.activeElement?.tagName;
      if (tag === 'INPUT' || tag === 'TEXTAREA') {
        return;
      }
      e.preventDefault();
      post('toggleFocus');
    }
  });

  window.addEventListener('message', (event) => {
    const data = event.data || {};
    switch (data.action) {
      case 'openList':
        if (data.defaults) defaults = { ...defaults, ...data.defaults };
        openList(data.paths || []);
        freecamHelp.classList.add('hidden');
        break;
      case 'openEdit':
        if (data.defaults) defaults = { ...defaults, ...data.defaults };
        openEdit(data.path || {});
        freecamHelp.classList.add('hidden');
        break;
      case 'syncPaths':
        paths = data.paths || [];
        if (!viewList.classList.contains('hidden')) renderPathList();
        break;
      case 'hideEditor':
        hideAll();
        break;
      case 'close':
        hideAll();
        freecamHelp.classList.add('hidden');
        break;
      case 'freecamControls':
        freecamHelp.classList.toggle('hidden', !data.show);
        if (data.show) {
          updateFreecamJumpUi(data.pointJump);
        } else {
          updateFreecamJumpUi(null);
        }
        break;
      case 'freecamPointJump':
        updateFreecamJumpUi(data);
        break;
      case 'playbackStatus':
      case 'previewProgress':
        if (playbackStatus) {
          playbackStatus.classList.toggle('hidden', !data.show);
          if (data.show) {
            playbackStatus.classList.toggle('is-preview', !!data.isPreview);
            if (playbackPreviewMeta) {
              playbackPreviewMeta.classList.toggle('hidden', !data.isPreview);
            }
            if (data.isPreview) {
              if (previewCounter) previewCounter.textContent = `${data.current || 1} / ${data.total || 1}`;
              if (previewPhase) {
                const phaseLabels = {
                  start: '開始中',
                  move: '移動中',
                  hold: '停止中',
                  loop: '最初へ移動中',
                  loop_hold: '最初で停止中',
                  return: '視点復帰中',
                };
                previewPhase.textContent = phaseLabels[data.phase] || '';
              }
            }
            if (playbackSkipHint) {
              playbackSkipHint.classList.toggle('hidden', data.allowSkip === false);
            }
          } else {
            playbackStatus.classList.remove('is-preview');
          }
        }
        break;
      case 'setFocusMode':
        if (focusHintText) {
          focusHintText.textContent = data.uiFocus ? '移動操作に切替' : 'UI操作に切替';
        }
        if (focusHint) {
          focusHint.classList.toggle('hint-right-center', !data.uiFocus);
        }
        if (currentView) {
          const concealed = !data.uiFocus;
          viewList.classList.toggle('panel-concealed', concealed);
          viewEdit.classList.toggle('panel-concealed', concealed);
        }
        break;
      default:
        break;
    }
  });
})();
