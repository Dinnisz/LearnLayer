// Phones get their own cut of each recording (a tighter crop with the text at a readable size), so the video
// swaps its sources and poster for the `-m` files when the screen is narrow. Done before the first play.
export function mobileSources(video: HTMLVideoElement) {
  const base = video.dataset.m;
  if (!base) return;
  const wide = { poster: video.poster, sources: [...video.querySelectorAll('source')].map((s) => [s.src, s.type]) };
  const query = matchMedia('(max-width: 699px)');
  const apply = () => {
    const phone = query.matches;
    const urls: [string, string][] = phone ? [[`${base}.webm`, 'video/webm'], [`${base}.mp4`, 'video/mp4']] : (wide.sources as [string, string][]);
    video.poster = phone ? `${base}-poster.jpg` : wide.poster;
    video.querySelectorAll('source').forEach((s) => s.remove());
    for (const [src, type] of urls) { const s = document.createElement('source'); s.src = src; s.type = type; video.append(s); }
    video.load();
  };
  if (query.matches) apply();
  query.addEventListener('change', apply);
}
