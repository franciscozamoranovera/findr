/*
    Reduce y normaliza la foto de perfil de un médico antes de subirla a R2.

    - Corrige la orientación según EXIF (fotos de celular giradas)
    - Máximo 600 px de ancho, sin agrandar fotos más chicas
      (la tarjeta de búsqueda mide ~303 px de ancho → 600 px cubre pantallas retina)
    - Fondo blanco para PNG/WebP con transparencia
    - JPEG calidad 85 (mozjpeg): una foto típica queda entre 10 y 40 KB
*/

export const AVATAR_MAX_WIDTH = 600
const AVATAR_QUALITY = 85
const MAX_INPUT_BYTES = 15 * 1024 * 1024 // 15 MB

export class AvatarError extends Error {
    constructor(message, status = 400) {
        super(message)
        this.status = status
    }
}

/**
 * @param {File} file  archivo recibido en el FormData
 * @returns {Promise<{ file: File, info: { inputBytes: number, outputBytes: number, width: number, height: number } }>}
 */
export async function optimizeAvatar(file) {
    if (!file || typeof file.arrayBuffer !== 'function') {
        throw new AvatarError('El campo "file" no es un archivo')
    }
    if (file.type && !file.type.startsWith('image/')) {
        throw new AvatarError(`Tipo de archivo no permitido: ${file.type}. Sube una imagen (JPG, PNG o WebP)`, 415)
    }
    if (file.size > MAX_INPUT_BYTES) {
        throw new AvatarError(`La imagen pesa ${(file.size / 1024 / 1024).toFixed(1)} MB; el máximo es 15 MB`, 413)
    }

    const { default: sharp } = await import('sharp')
    const input = Buffer.from(await file.arrayBuffer())

    let output
    try {
        output = await sharp(input, { failOn: 'error' })
            .rotate()
            .resize({ width: AVATAR_MAX_WIDTH, withoutEnlargement: true })
            .flatten({ background: '#ffffff' })
            .jpeg({ quality: AVATAR_QUALITY, mozjpeg: true })
            .toBuffer({ resolveWithObject: true })
    } catch (err) {
        throw new AvatarError(`No se pudo procesar la imagen (${err.message}). Usa JPG, PNG o WebP`, 415)
    }

    return {
        file: new File([output.data], 'avatar.jpg', { type: 'image/jpeg' }),
        info: {
            inputBytes: input.length,
            outputBytes: output.data.length,
            width: output.info.width,
            height: output.info.height,
        },
    }
}
