import { withSavedCode } from './promo';

// "Send the link to my computer" on phones: the system share sheet (Mail, Messages, WhatsApp, AirDrop…) where there is
// one, otherwise the link goes to the clipboard and the button says so. An influencer code goes along with the link.
export function wireShareButtons(): void {
  for (const button of document.querySelectorAll<HTMLButtonElement>('[data-share-link]')) {
    if (button.dataset.wired) continue;
    button.dataset.wired = '1';
    button.addEventListener('click', async () => {
      const url = withSavedCode(new URL(button.dataset.shareLink ?? '/', location.origin)).toString();
      const title = button.dataset.shareTitle ?? document.title;
      const text = button.dataset.shareText ?? '';
      if (navigator.share) {
        try {
          await navigator.share({ title, text, url });
          return;
        } catch (error) {
          if (error instanceof DOMException && error.name === 'AbortError') return;
        }
      }
      try {
        await navigator.clipboard.writeText(url);
      } catch {
        window.prompt(title, url);
        return;
      }
      const label = button.querySelector('span') ?? button;
      const before = label.textContent;
      label.textContent = button.dataset.copied ?? url;
      window.setTimeout(() => (label.textContent = before), 4000);
    });
  }
}
