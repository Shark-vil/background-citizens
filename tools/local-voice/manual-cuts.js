(() => {
  const dialog = $('cutDialog');
  const canvas = $('cutWave');
  const paint = canvas.getContext('2d');
  const minLength = 150;
  const selectionFields = [$('cutSelectStart'), $('cutSelectEnd')];
  const drafts = new Map();
  const dxDrafts = new Map();
  let context, source, buffer, restored, take, rows, bounds, original, retained, total, selected = 0;
  let selection, selectionStart;
  let playback, drag, installing = false;
  let peaks, peakWidth = 0;
  let playbackBuffer, wet, dxVersion = 0, playVersion = 0;

  const seconds = ms => (ms / 1000).toFixed(2) + ' с';
  const clamp = (value, min, max) => Math.min(max, Math.max(min, value));

  function status(text, error = false) {
    $('cutStatus').textContent = text;
    $('cutStatus').classList.toggle('error', error);
  }

  function initialRanges() {
    if (total < rows.length * minLength) return [];
    if (take.ranges) return take.ranges.map(pair => pair.map(value => Math.min(total, Math.round(value * 1000))));
    if (take.cues.length === rows.length) {
      const points = [...take.cues.map(cue => Math.round(cue.start * 1000)), total];
      if (points.every((point, index) => !index || point - points[index - 1] >= minLength)) {
        return points.slice(0, -1).map((point, index) => [point, points[index + 1]]);
      }
    }
    const weights = rows.map(row => Math.max(1, (rowOptions(row).text ?? row.text).length));
    const sum = weights.reduce((a, b) => a + b, 0);
    const extra = total - rows.length * minLength;
    let start = 0, used = 0;
    return weights.map((weight, index) => {
      used += weight;
      const end = minLength * (index + 1) + Math.round(extra * used / sum);
      const range = [start, end];
      start = end;
      return range;
    });
  }

  function draw() {
    const width = canvas.clientWidth, height = canvas.clientHeight;
    if (!buffer || !width || !height) return;
    const dpi = window.devicePixelRatio || 1;
    const pixelWidth = Math.round(width * dpi), pixelHeight = Math.round(height * dpi);
    if (canvas.width !== pixelWidth) canvas.width = pixelWidth;
    if (canvas.height !== pixelHeight) canvas.height = pixelHeight;
    paint.setTransform(dpi, 0, 0, dpi, 0, 0);
    paint.fillStyle = '#15191f';
    paint.fillRect(0, 0, width, height);
    const x = time => time * width / total;
    bounds.forEach(([start, end], index) => {
      paint.fillStyle = index === selected ? '#294940' : '#203138';
      paint.fillRect(x(start), 0, x(end - start), height);
    });
    if (peakWidth !== width) {
      peakWidth = width;
      const data = buffer.getChannelData(0);
      peaks = Array.from({length: width}, (_, pixel) => {
        const from = Math.floor(pixel * data.length / width);
        const to = Math.floor((pixel + 1) * data.length / width);
        let low = 0, high = 0;
        for (let i = from; i < to; i++) {
          low = Math.min(low, data[i]);
          high = Math.max(high, data[i]);
        }
        return [low, high];
      });
    }
    paint.strokeStyle = '#aadbce';
    paint.beginPath();
    peaks.forEach(([low, high], pixel) => {
      paint.moveTo(pixel + 0.5, (1 - high) * height / 2);
      paint.lineTo(pixel + 0.5, (1 - low) * height / 2);
    });
    paint.stroke();
    if ($('cutSelect').checked && selection) {
      const [start, end] = selection;
      paint.fillStyle = '#ffae6066';
      paint.fillRect(x(start), 0, x(end - start), height);
    }
    bounds.forEach(([start, end], index) => {
      paint.fillStyle = index === selected ? '#eafaf4' : '#819c9c';
      for (const [time, side] of [[start, 1], [end, -1]]) {
        const edge = x(time);
        paint.fillRect(edge - 0.75, 0, 1.5, height);
        paint.fillRect(edge + (side < 0 ? -8 : 0), side > 0 ? 0 : height - 12, 8, 12);
      }
      if (x(end - start) >= 24) {
        paint.font = 'bold 13px system-ui';
        paint.textAlign = 'center';
        paint.fillText(rows[index].number, x((start + end) / 2), 25);
      }
    });
    if (playback) {
      const elapsed = playbackTime(playback);
      const part = playback.parts.find(part => elapsed < part.at + part.end - part.start);
      if (!part) return;
      paint.fillStyle = '#ffd18a';
      paint.fillRect(x(part.start + elapsed - part.at), 0, 1.5, height);
    }
  }

  function controls() {
    const range = bounds[selected];
    const editable = Boolean(range) && !installing;
    $('cutPlayRaw').disabled = !buffer;
    $('cutPlayAll').disabled = !buffer || !bounds.length;
    drawDx('cut', !buffer || installing);
    for (const id of ['cutPlayPiece', 'cutReset', 'cutPreview', 'cutInstall', 'cutStart', 'cutEnd']) $(id).disabled = !editable;
    $('cutSelect').disabled = !editable;
    for (const id of ['cutSelectStart', 'cutSelectEnd']) $(id).disabled = !editable;
    $('cutRemove').disabled = !editable || !selection || selection[0] === selection[1];
    for (const [index, button] of [...$('cutFragments').children].entries()) {
      button.setAttribute('aria-pressed', index === selected);
    }
    if (range) {
      const [start, end] = range;
      $('cutStart').min = bounds[selected - 1]?.[1] ?? 0;
      $('cutStart').max = end - minLength;
      $('cutStart').value = start;
      $('cutEnd').min = start + minLength;
      $('cutEnd').max = bounds[selected + 1]?.[0] ?? total;
      $('cutEnd').value = end;
      $('cutStartTime').value = seconds(start);
      $('cutEndTime').value = seconds(end);
      const row = rows[selected];
      const slot = row.slot ? ` · Время реплики в игре: ${row.slot.toFixed(2)} с` : '';
      $('cutPhrase').textContent = `Реплика ${row.number} · ${rowOptions(row).text ?? row.text} · ${seconds(end - start)}${slot}`;
    } else {
      $('cutPhrase').textContent = '';
      $('cutStartTime').value = $('cutEndTime').value = '';
    }
    draw();
  }

  function changeEdge(index, edge, time) {
    stop();
    const range = bounds[index];
    const before = bounds[index - 1]?.[1] ?? 0;
    const after = bounds[index + 1]?.[0] ?? total;
    range[edge] = edge === 0
      ? clamp(Math.round(time), before, range[1] - minLength)
      : clamp(Math.round(time), range[0] + minLength, after);
    drafts.set(take.id, {bounds, retained});
    controls();
  }

  function stop() {
    playVersion++;
    if (!playback) return;
    const sources = playback.sources;
    playback = undefined;
    for (const source of sources) {
      source.onended = null;
      source.stop();
      source.disconnect();
    }
    $('cutStop').disabled = true;
    draw();
  }

  function playbackTime(playing) {
    return Math.max(playing.from, (context.currentTime - playing.started) * 1000);
  }

  async function play(ranges, from = 0) {
    stop();
    const version = playVersion;
    await context.resume();
    if (version !== playVersion || !dialog.open || !playbackBuffer) return;
    let length = 0;
    const parts = ranges.map(([start, end]) => {
      const part = {start, end, at: length};
      length += end - start;
      return part;
    });
    if (from >= length) return;
    const started = context.currentTime + 0.02 - from / 1000;
    const sources = [];
    const playing = {ranges, parts, sources, from, started};
    playback = playing;
    for (const {start, end, at} of parts) {
      const passed = Math.max(0, from - at);
      if (passed >= end - start) continue;
      const source = context.createBufferSource();
      source.buffer = playbackBuffer;
      source.connect(context.destination);
      source.start(started + (at + passed) / 1000, (start + passed) / 1000, (end - start - passed) / 1000);
      sources.push(source);
    }
    $('cutStop').disabled = false;
    sources.at(-1).onended = () => { if (playback === playing) stop(); };
    const step = () => {
      if (playback !== playing) return;
      draw();
      requestAnimationFrame(step);
    };
    step();
  }

  async function refreshDx() {
    const draft = readDx('cut');
    dxDrafts.set(take.id, draft);
    drawDx('cut', !buffer || installing);
    if (!buffer) return;
    const version = ++dxVersion;
    const enabled = draft.use_dxrevive && draft.dxrevive_mix > 0;
    let next;
    if (enabled) {
      const key = `${draft.dxrevive_preset}/${draft.dxrevive_mix}`;
      if (wet?.key !== key) {
        wet = {key, audio: request('dxrevive-preview', {take: take.id, ...draft}, true)
          .then(data => context.decodeAudioData(data))};
      }
      const job = wet;
      $('cutDxState').textContent = 'Обработка dxRevive…';
      try {
        next = await job.audio;
      } catch (error) {
        if (wet === job) wet = undefined;
        if (version !== dxVersion || !dialog.open) return;
        $('cutDxEnabled').checked = false;
        await refreshDx();
        $('cutDxState').textContent = error.message;
        return;
      }
    }
    if (version !== dxVersion || !dialog.open) return;
    $('cutDxState').textContent = enabled ? 'С обработкой' : 'Исходный звук';
    if (next === restored) return;
    restored = next;
    playbackBuffer = restored ? editedAudio(restored) : buffer;
    if (playback) await play(playback.ranges, playbackTime(playback));
  }

  function editedAudio(audio) {
    if (!retained) return audio;
    const spans = retained.map(pair => pair.map(ms => Math.min(audio.length, Math.round(ms * audio.sampleRate / 1000))))
      .filter(([start, end]) => end > start);
    const length = spans.reduce((sum, [start, end]) => sum + end - start, 0);
    const edited = context.createBuffer(audio.numberOfChannels, length, audio.sampleRate);
    for (let channel = 0; channel < audio.numberOfChannels; channel++) {
      const data = audio.getChannelData(channel);
      let offset = 0;
      for (const [start, end] of spans) {
        edited.copyToChannel(data.subarray(start, end), channel, offset);
        offset += end - start;
      }
    }
    return edited;
  }

  function updateWave() {
    buffer = editedAudio(source);
    playbackBuffer = restored ? editedAudio(restored) : buffer;
    total = Math.floor(buffer.duration * 1000 + 1e-6);
    $('cutDuration').textContent = seconds(total);
    peakWidth = 0;
    setSelection(0, 0);
  }

  function setSelection(start, end) {
    selection = [Math.min(start, end), Math.max(start, end)];
    for (const [index, field] of selectionFields.entries()) {
      field.max = total / 1000;
      field.value = selection[index] / 1000;
    }
  }

  function removeSelection() {
    const [start, end] = selection;
    const moved = bounds.map(pair => pair.map(time => time - clamp(time - start, 0, end - start)));
    if (moved.some(([from, to]) => to - from < minLength)) {
      status('После удаления каждая реплика должна остаться не короче 0,15 с.', true);
      return;
    }
    stop();
    let offset = 0;
    // Keep source-time spans so successive deletions reuse the original recording.
    retained = (retained ?? [[0, source.duration * 1000]]).flatMap(([from, to]) => {
      const toSource = time => from + clamp(time - offset, 0, to - from);
      const pieces = [[from, toSource(start)], [toSource(end), to]];
      offset += to - from;
      return pieces.filter(([a, b]) => b - a > 1e-6);
    });
    bounds = moved;
    drafts.set(take.id, {bounds, retained});
    updateWave();
    status(`Удалено ${seconds(end - start)}. Проверь границы перед сохранением.`);
    controls();
  }

  function timeAt(event) {
    const box = canvas.getBoundingClientRect();
    return clamp((event.clientX - box.left) / box.width, 0, 1) * total;
  }

  canvas.onpointerdown = event => {
    if (!bounds.length || installing || event.button !== 0) return;
    const time = timeAt(event);
    if ($('cutSelect').checked) {
      stop();
      selectionStart = Math.round(time);
      setSelection(selectionStart, selectionStart);
      canvas.setPointerCapture(event.pointerId);
      controls();
      return;
    }
    const radius = 8 * total / canvas.clientWidth;
    // At a shared boundary the upper handle moves the start and the lower handle moves the end.
    const heightRatio = (event.clientY - canvas.getBoundingClientRect().top) / canvas.clientHeight;
    const upper = heightRatio < 0.5;
    const edges = bounds.flatMap((range, index) => range.map((point, edge) => ({point, index, edge})));
    edges.sort((a, b) => Math.abs(a.point - time) - Math.abs(b.point - time)
      || (upper ? a.edge - b.edge : b.edge - a.edge));
    if (Math.abs(edges[0].point - time) <= radius) {
      drag = edges[0];
      const joint = bounds.findIndex((range, index) => range[1] === drag.point && bounds[index + 1]?.[0] === drag.point);
      if (joint >= 0 && heightRatio > 0.25 && heightRatio < 0.75) drag.joint = joint;
      selected = drag.index;
      canvas.setPointerCapture(event.pointerId);
    } else {
      const index = bounds.findIndex(([start, end]) => time >= start && time < end);
      if (index >= 0) selected = index;
    }
    controls();
  };
  canvas.onpointermove = canvas.onpointerup = event => {
    if (installing || (!drag && selectionStart === undefined)) return;
    const time = timeAt(event);
    if (selectionStart !== undefined) {
      setSelection(selectionStart, Math.round(time));
      controls();
      return;
    }
    if (drag.joint === undefined) {
      changeEdge(drag.index, drag.edge, time);
      return;
    }
    stop();
    const left = bounds[drag.joint], right = bounds[drag.joint + 1];
    left[1] = right[0] = clamp(Math.round(time), left[0] + minLength, right[1] - minLength);
    drafts.set(take.id, {bounds, retained});
    controls();
  };
  canvas.onlostpointercapture = () => { drag = selectionStart = undefined; };
  function showSelectionMode() {
    $('cutSelection').hidden = !$('cutSelect').checked;
    canvas.classList.toggle('selecting', $('cutSelect').checked);
  }
  $('cutSelect').onchange = () => {
    setSelection(0, 0);
    showSelectionMode();
    controls();
  };
  for (const field of selectionFields) field.oninput = () => {
    const [start, end] = selectionFields.map(input => Math.round(input.valueAsNumber * 1000));
    selection = start >= 0 && end <= total && end > start ? [start, end] : undefined;
    controls();
  };
  $('cutRemove').onclick = removeSelection;
  $('cutStart').oninput = () => changeEdge(selected, 0, Number($('cutStart').value));
  $('cutEnd').oninput = () => changeEdge(selected, 1, Number($('cutEnd').value));
  $('cutDxMix').oninput = () => drawDx('cut');
  for (const field of Object.values(dxFields('cut'))) field.onchange = () => refreshDx().catch(error => status(error.message, true));
  $('cutPlayRaw').onclick = () => play([[0, total]]).catch(error => status(error.message, true));
  $('cutPlayAll').onclick = () => play(bounds).catch(error => status(error.message, true));
  $('cutPlayPiece').onclick = () => play([bounds[selected]]).catch(error => status(error.message, true));
  $('cutStop').onclick = stop;
  $('cutReset').onclick = () => {
    stop();
    ({bounds, retained} = structuredClone(original));
    drafts.delete(take.id);
    updateWave();
    status('Правки сброшены.');
    controls();
  };
  async function apply(install) {
    if (installing) return;
    installing = true;
    beginJobNotice();
    showJobProgress($('cutProgress'), {running: true});
    controls();
    try {
      await request('cuts', {take: take.id, ranges: bounds.map(pair => pair.map(value => value / 1000)),
        retained: retained?.map(pair => pair.map(value => value / 1000)) ?? null,
        install, settings: draft(), ...readDx('cut')});
      await watch();
    } catch (error) {
      finishJobNotice({error: true});
      $('cutProgress').hidden = true;
      installing = false;
      status(error.message, true);
      controls();
    }
  }
  $('cutPreview').onclick = () => apply(false);
  $('cutInstall').onclick = () => apply(true);
  dialog.addEventListener('close', () => { dxVersion++; stop(); });
  new ResizeObserver(draw).observe(canvas);

  window.cutEditor = {
    async open(info, clipRows) {
      stop();
      take = info;
      rows = clipRows;
      source = buffer = playbackBuffer = restored = wet = undefined;
      $('cutSelect').checked = false;
      showSelectionMode();
      selection = undefined;
      showDx('cut', dxDrafts.get(info.id) ?? settings);
      $('cutDxState').textContent = '';
      bounds = [];
      selected = 0;
      peakWidth = 0;
      paint.clearRect(0, 0, canvas.width, canvas.height);
      $('cutDuration').textContent = '';
      $('cutProgress').hidden = true;
      $('cutFragments').replaceChildren();
      const row = rows[0];
      $('cutSubtitle').textContent = `${row.folder.split('/')[1]} · ${speakerLabel(row)} · ${row.female ? 'Женский голос' : 'Мужской голос'} · Реплик: ${rows.length}`;
      status('Загрузка дорожки…');
      dialog.showModal();
      dialog.querySelector('.cut-body').scrollTop = 0;
      controls();
      try {
        context ??= new AudioContext();
        const query = new URLSearchParams({clip: info.anchor, take: '1', v: info.id});
        const response = await fetch('/api/audio?' + query);
        if (!response.ok) throw new Error('Дорожка недоступна. Запусти предпрослушивание ещё раз.');
        const audio = await context.decodeAudioData(await response.arrayBuffer());
        if (!dialog.open || take !== info) return;
        source = audio;
        retained = take.retained?.map(pair => pair.map(value => value * 1000));
        updateWave();
        original = {bounds: initialRanges(), retained};
        ({bounds, retained} = drafts.get(take.id) ?? structuredClone(original));
        if (drafts.has(take.id)) updateWave();
        $('cutFragments').replaceChildren(...bounds.map((_, index) => {
          const button = document.createElement('button');
          const row = rows[index];
          button.textContent = row.number + '. ' + (rowOptions(row).text ?? row.text);
          button.onclick = () => { stop(); selected = index; controls(); };
          return button;
        }));
        status(bounds.length ? (info.split_error ? 'Проверь границы перед сохранением. ' + info.split_error : '')
          : 'Дорожка слишком короткая для такого числа реплик.', !bounds.length);
        controls();
        await refreshDx();
      } catch (error) {
        if (dialog.open && take === info) status(error.message, true);
      }
    },
    showStatus(result) {
      if (!installing) return;
      showJobProgress($('cutProgress'), result);
      status(result.message, result.error);
      installing = result.running;
      if (!installing && !result.error) {
        original = structuredClone({bounds, retained});
        drafts.delete(take.id);
      }
      controls();
    }
  };
})();
