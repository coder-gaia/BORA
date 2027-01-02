const motion = document.querySelector('#motion');
const recording = document.querySelector('picture source');
const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

function showRecording(play) {
  recording.media = play ? 'all' : 'not all';
  motion.textContent = play ? 'Ver imagem estática' : 'Ver gravação';
}

motion.hidden = false;
motion.addEventListener('click', () => showRecording(recording.media !== 'all'));
reduced.addEventListener('change', () => showRecording(!reduced.matches));
showRecording(!reduced.matches);

const statusBox = document.querySelector('.status');
const title = statusBox.querySelector('strong');
const detail = document.querySelector('#detail');
const retry = document.querySelector('#retry');
const initialTitle = title.textContent;
const initialDetail = detail.textContent;

function stopWaiting(message) {
  statusBox.classList.add('error');
  title.textContent = 'A demonstração ainda não abriu';
  detail.textContent = message;
  retry.hidden = false;
  retry.removeAttribute('aria-disabled');
}

async function waitForDemo() {
  // Keep the button in the tab order when the visitor retries.
  if (retry.getAttribute('aria-disabled') === 'true') return;
  retry.setAttribute('aria-disabled', 'true');
  statusBox.classList.remove('error');
  title.textContent = initialTitle;
  detail.textContent = initialDetail;
  const deadline = Date.now() + 10 * 60_000;
  let failures = 0;
  while (Date.now() < deadline) {
    let status;
    try {
      const response = await fetch('/partida/status', {
        cache: 'no-store',
        redirect: 'error',
        signal: AbortSignal.timeout(10_000),
      });
      status = response.status;
    } catch {
      // A temporary connection failure can occur while the server starts.
    }
    if (status === 200) {
      // A deployment may restart between the health check and this navigation.
      history.replaceState({ ...history.state, boraReloadedAt: Date.now() }, '');
      window.location.reload();
      return;
    }
    failures = status === 202 ? 0 : failures + 1;
    if (failures >= 3) {
      stopWaiting('Não conseguimos verificar o servidor. Confira sua conexão e tente novamente.');
      return;
    }
    await new Promise((resolve) => setTimeout(resolve, 4_000));
  }
  stopWaiting(
    'O servidor está demorando para iniciar. Tente novamente ou veja o código no GitHub.',
  );
}

retry.addEventListener('click', waitForDemo);
if (Date.now() - history.state?.boraReloadedAt < 60_000) {
  stopWaiting('O servidor voltou a iniciar. Tente novamente para acompanhar a preparação.');
} else {
  void waitForDemo();
}
