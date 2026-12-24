import { NextResponse, type NextRequest } from 'next/server'
import { createClient } from '@/lib/supabase/server'

const SIGNED_URL_SECONDS = 60

// Yetkiyi veritabanı kuralı verir: imzalı adres yalnızca onaylı üye veya yönetici için üretilir.
export async function GET(request: NextRequest) {
  const path = request.nextUrl.searchParams.get('path')
  const downloadName = request.nextUrl.searchParams.get('ad')
  if (!path) return new NextResponse('Dosya bulunamadı.', { status: 404 })

  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.redirect(new URL('/login', request.url))

  const { data, error } = await supabase.storage
    .from('documents')
    .createSignedUrl(path, SIGNED_URL_SECONDS, downloadName ? { download: downloadName } : undefined)
  if (error || !data) return new NextResponse('Dosya bulunamadı.', { status: 404 })

  const response = NextResponse.redirect(data.signedUrl)
  response.headers.set('Cache-Control', 'private, no-store')
  return response
}
