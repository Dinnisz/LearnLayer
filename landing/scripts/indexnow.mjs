// Tells Bing and the other IndexNow engines that the public pages changed. Run after a deploy: npm run indexnow
// The key is public by design: the engines check it against /<key>.txt on the site.
const site = 'https://getlearnlayer.com';
const key = '0c8019fe108402b195b86f18561772b7';

const sitemap = await fetch(`${site}/sitemap.xml`);
if (!sitemap.ok) throw new Error(`sitemap.xml answered ${sitemap.status}: deploy the site first`);
const urlList = [...(await sitemap.text()).matchAll(/<loc>([^<]+)<\/loc>/g)].map((match) => match[1]);

const response = await fetch('https://api.indexnow.org/indexnow', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json; charset=utf-8' },
  body: JSON.stringify({ host: new URL(site).host, key, keyLocation: `${site}/${key}.txt`, urlList }),
});
if (!response.ok) throw new Error(`IndexNow answered ${response.status}: ${await response.text()}`);
console.log(`IndexNow accepted ${urlList.length} pages (${response.status}).`);
