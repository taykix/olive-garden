// 'documents' bucket'ı herkese açık değildir. Dosya bağlantıları /dosya adresinden geçer;
// orada kullanıcının oturumuyla kısa ömürlü imzalı bir adres üretilir (bkz. src/app/dosya/route.ts).
export function documentHref(path: string, downloadName?: string | null): string {
  const params = new URLSearchParams({ path })
  if (downloadName) params.set('ad', downloadName)
  return `/dosya?${params}`
}
