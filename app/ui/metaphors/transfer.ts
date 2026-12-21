/** A copy travels over the raised figure. Never edit or reveal the exercise itself. */
export function transfer(text: string, from: DOMRect, x: number, y: number) {
  if (!text || !from.width || x < 0 || x > innerWidth || y < 0 || y > innerHeight) return;
  const token = document.createElement("div");
  token.setAttribute("aria-hidden", "true");
  token.className = "met-transfer";
  token.textContent = text;
  const left = from.left + from.width / 2,
    top = from.top + from.height / 2;
  token.style.left = left + "px";
  token.style.top = top + "px";
  document.body.append(token);
  const animation = token.animate(
    [
      { opacity: 0 },
      { opacity: 1, offset: 0.22 },
      { opacity: 1, offset: 0.78 },
      { opacity: 0, transform: "translate(" + (x - left) + "px," + (y - top) + "px) scale(.8)" },
    ],
    { duration: 540, easing: "ease-in-out" },
  );
  animation.oncancel = animation.onfinish = () => token.remove();
  return () => {
    animation.cancel();
    token.remove();
  };
}
