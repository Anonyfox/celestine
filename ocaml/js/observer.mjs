export function observerSite({ latitude, longitude, elevation = 0 }) {
  if (![latitude, longitude, elevation].every(Number.isFinite))
    throw new TypeError('Expected numeric observer coordinates');
  return { latitude, longitude, elevation };
}
