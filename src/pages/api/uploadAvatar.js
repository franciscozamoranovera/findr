/* 
    Endpoint unificado que puede:
    1. Recibir FormData (file + doctorId) → Sube a R2 y guarda en Supabase
    2. Recibir JSON (url + doctorId) → Solo guarda en Supabase
*/

import { updateDoctorAvatar } from "../../components/backend/updateDoctorAvatar";
import { optimizeAvatar, AvatarError } from "../../lib/optimizeAvatar";

// Comparación en tiempo constante para no filtrar el token por tiempos de respuesta
function sameToken(received, expected) {
    if (!received || !expected || received.length !== expected.length) return false
    let diff = 0
    for (let i = 0; i < expected.length; i++) diff |= received.charCodeAt(i) ^ expected.charCodeAt(i)
    return diff === 0
}

export async function POST(context) {
    // ========================================
    // AUTH: solo administradores con ADMIN_API_TOKEN (Authorization: Bearer <token>)
    // ========================================
    const adminToken = import.meta.env.ADMIN_API_TOKEN
    const authHeader = context.request.headers.get('authorization') || ''
    const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : ''
    if (!sameToken(bearer, adminToken)) {
        return new Response(JSON.stringify({ error: 'Unauthorized' }), {
            status: 401,
            headers: { 'Content-Type': 'application/json' }
        })
    }

    console.log('=== UPLOAD AVATAR ENDPOINT ===')

    try {


        const contentType = context.request.headers.get('content-type') || ''
        /* 
            - contentType: Dectect what kind of content are getting receiving by reding the content-type of the request. if dont exist add ''
            - context: object created every time the client make a request (HTTP) to the endpoint and passes it as 'context'. This is made by Astro 
                context = {
                    request:,
                    params: ,
                    url: ,
                    locals: ,
                    redirect: ,
                    // ... y más propiedades
} 
            - context.request:
                context.request = {
                method: "POST",           // El método HTTP
                url: "http://localhost:4321/api/uploadAvatar",
                headers: Headers {        // Los headers HTTP
                    'content-type': 'multipart/form-data',
                    'user-agent': 'PostmanRuntime/7.32.0',
                    // ...
                },
            - flow information: Post Request from Client (postman) -> Astro receive HTTP request -> Astro create the object 'context' where store the formData -> Astro calls POST(context) fn when detect a request from client -> we use context.request -> endpoint return a response -> response is sent by Astro to client.
        */


        // ========================================
        // CASO 1: FormData (archivo completo, first time uploading an url)
        // ========================================

        if (contentType.includes('multipart/form-data')) {
            /* 
                'multipart/form-data': format to send HTTP req, focused on file upliading (form-data)

                Example:
                ┌─────────────────────────────────────────────┐
                │  Petición HTTP                              │
                ├─────────────────────────────────────────────┤
                │  POST /api/uploadAvatar                     │
                │  Content-Type: multipart/form-data          │
                ├─────────────────────────────────────────────┤
                │                                             │
                │  ┌──────────────────────────────────────┐   │
                │  │ PARTE 1: Campo "doctorId" (texto)    │   │
                │  │ name="doctorId"                      │   │
                │  │ value="43489479-1a29..."             │   │
                │  └──────────────────────────────────────┘   │
                │                                             │
                │  ┌──────────────────────────────────────┐   │
                │  │ PARTE 2: Campo "file" (archivo)      |   │ 
                │  │ name="file"                          │   │
                │  │ filename="avatar.jpg"                │   │
                │  │ Content-Type: image/jpeg             │   │
                │  │ [BYTES DE LA IMAGEN]                 │   │
                │  └──────────────────────────────────────┘   │
                │                                             │
                └─────────────────────────────────────────────┘

            */

            console.log('📦 Recibiendo FormData (archivo)')

            const formData = await context.request.formData()
            const file = formData.get('file')
            const doctorId = formData.get('doctorId')

            /* 
                For a response, we took formData, file and doctorID

            */

            console.log('📄 Doctor ID:', doctorId)
            console.log('📁 File:', file?.name, file?.type, file?.size)

            if (!file || !doctorId) {
                return new Response(JSON.stringify({
                    error: "Missing file or doctorId"
                }), {
                    status: 400,
                    headers: { 'Content-Type': 'application/json' }
                })
            }

            // Reducir y normalizar la foto (máx. 600 px, JPEG) antes de subirla
            const { file: avatar, info } = await optimizeAvatar(file)
            console.log(`🗜️ Optimizada: ${Math.round(info.inputBytes / 1024)} KB → ${Math.round(info.outputBytes / 1024)} KB (${info.width}x${info.height})`)

            // Subir al worker
            console.log('📤 Subiendo a Worker/R2...')
            const workerFormData = new FormData()
            workerFormData.append('file', avatar)
            workerFormData.append('doctor_id', doctorId)
            workerFormData.append('type', 'avatar')

            const workerResponse = await fetch('https://medicos-cdn.findritchile.workers.dev', {
                method: 'POST',
                headers: { 'X-Upload-Token': import.meta.env.WORKER_UPLOAD_TOKEN },
                body: workerFormData
            })

            if (!workerResponse.ok) {
                const errorText = await workerResponse.text()
                console.error('❌ Error del Worker:', errorText)
                throw new Error(`Worker error: ${errorText}`)
            }

            const workerData = await workerResponse.json()

            if (!workerData.url) {
                throw new Error('Worker no devolvió URL')
            }

            // La foto nueva reemplaza a la anterior en la misma ruta de R2:
            // ?v= cambia la URL para que la caché de Cloudflare y del navegador no muestre la vieja
            const publicUrl = `${workerData.url.split('?')[0]}?v=${Date.now()}`

            console.log('✅ URL de R2:', publicUrl)

            // Guardar en Supabase
            console.log('💾 Guardando en Supabase...')
            await updateDoctorAvatar({
                doctorId,
                publicUrl
            })

            console.log('✅ Todo completado')

            return new Response(JSON.stringify({
                success: true,
                doctorId: doctorId,
                url: publicUrl,
                message: 'Avatar subido y guardado'
            }), {
                status: 200,
                headers: { 'Content-Type': 'application/json' }
            })
        }

        // ========================================
        // CASO 2: JSON (solo URL)
        // ========================================
        else if (contentType.includes('application/json')) {
            console.log('📝 Recibiendo JSON (solo URL)')

            const body = await context.request.json()
            const { doctorId, url } = body

            console.log('📄 Doctor ID:', doctorId)
            console.log('🔗 URL:', url)

            if (!doctorId || !url) {
                return new Response(JSON.stringify({
                    error: "Missing doctorId or url"
                }), {
                    status: 400,
                    headers: { 'Content-Type': 'application/json' }
                })
            }

            // Solo guardar en Supabase
            console.log('💾 Guardando en Supabase...')
            await updateDoctorAvatar({
                doctorId,
                publicUrl: url
            })

            console.log('✅ URL guardada')

            return new Response(JSON.stringify({
                success: true,
                message: 'URL guardada en Supabase'
            }), {
                status: 200,
                headers: { 'Content-Type': 'application/json' }
            })
        }

        // ========================================
        // CASO 3: Content-Type no soportado
        // ========================================
        else {
            return new Response(JSON.stringify({
                error: "Unsupported Content-Type. Use multipart/form-data or application/json"
            }), {
                status: 415,
                headers: { 'Content-Type': 'application/json' }
            })
        }

    } catch (error) {
        console.error('❌ Error:', error)
        return new Response(JSON.stringify({
            success: false,
            error: error.message
        }), {
            status: error instanceof AvatarError ? error.status : 500,
            headers: { 'Content-Type': 'application/json' }
        })
    }
}



/* 
## Ahora tienes UN solo endpoint con 2 usos:

### **Uso 1: Subir archivo completo (Postman con form-data)**
```
POST http://localhost:4321/api/uploadAvatar

Body (form-data):
- file: [selecciona imagen]
- doctorId: "43489479-..."
```

### **Uso 2: Solo guardar URL (JSON)**
```
POST http://localhost:4321/api/uploadAvatar

Body (raw JSON):
{
  "doctorId": "43489479-...",
  "url": "https://cdn.findr.cl/..."
} */