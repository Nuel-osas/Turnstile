/**
 * File Encryption/Decryption Service
 * Uses Web Crypto API for AES-256-GCM encryption
 */

/**
 * Generate a random 256-bit AES key
 * @returns {Promise<CryptoKey>} AES key
 */
export async function generateSymmetricKey() {
    return await crypto.subtle.generateKey(
        {
            name: 'AES-GCM',
            length: 256,
        },
        true, // extractable
        ['encrypt', 'decrypt']
    );
}

/**
 * Export symmetric key to raw bytes
 * @param {CryptoKey} key - AES key
 * @returns {Promise<Uint8Array>} Key bytes
 */
export async function exportSymmetricKey(key) {
    const exported = await crypto.subtle.exportKey('raw', key);
    return new Uint8Array(exported);
}

/**
 * Import symmetric key from raw bytes
 * @param {Uint8Array} keyBytes - Key bytes
 * @returns {Promise<CryptoKey>} AES key
 */
export async function importSymmetricKey(keyBytes) {
    return await crypto.subtle.importKey(
        'raw',
        keyBytes,
        {
            name: 'AES-GCM',
            length: 256,
        },
        true,
        ['encrypt', 'decrypt']
    );
}

/**
 * Encrypt file data with AES-256-GCM
 * @param {ArrayBuffer} fileData - File data to encrypt
 * @param {CryptoKey} key - AES key
 * @returns {Promise<{encryptedData: Uint8Array, iv: Uint8Array}>} Encrypted data and IV
 */
export async function encryptFile(fileData, key) {
    // Generate random IV (96 bits for GCM)
    const iv = crypto.getRandomValues(new Uint8Array(12));
    
    // Encrypt
    const encryptedBuffer = await crypto.subtle.encrypt(
        {
            name: 'AES-GCM',
            iv: iv,
        },
        key,
        fileData
    );
    
    return {
        encryptedData: new Uint8Array(encryptedBuffer),
        iv: iv,
    };
}

/**
 * Decrypt file data with AES-256-GCM
 * @param {Uint8Array} encryptedData - Encrypted file data
 * @param {CryptoKey} key - AES key
 * @param {Uint8Array} iv - Initialization vector
 * @returns {Promise<ArrayBuffer>} Decrypted file data
 */
export async function decryptFile(encryptedData, key, iv) {
    try {
        const decryptedBuffer = await crypto.subtle.decrypt(
            {
                name: 'AES-GCM',
                iv: iv,
            },
            key,
            encryptedData
        );
        
        return decryptedBuffer;
    } catch (error) {
        console.error('Decryption failed:', error);
        throw new Error('Failed to decrypt file. The key or IV may be incorrect.');
    }
}

/**
 * Convert Uint8Array to Base64 string
 * @param {Uint8Array} bytes - Bytes to encode
 * @returns {string} Base64 string
 */
export function toBase64(bytes) {
    let binary = '';
    for (let i = 0; i < bytes.length; i++) {
        binary += String.fromCharCode(bytes[i]);
    }
    return btoa(binary);
}

/**
 * Convert Base64 string to Uint8Array
 * @param {string} base64 - Base64 string
 * @returns {Uint8Array} Decoded bytes
 */
export function fromBase64(base64) {
    const binary = atob(base64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
        bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
}

/**
 * Convert hex string to Uint8Array
 * @param {string} hex - Hex string
 * @returns {Uint8Array} Bytes
 */
export function fromHex(hex) {    // Ensure we have a string
    if (typeof hex !== 'string') {
        throw new TypeError(`fromHex expected string, got ${typeof hex}`);
    }
        // Remove 0x prefix if present
    const cleanHex = hex.startsWith('0x') ? hex.slice(2) : hex;
    const bytes = new Uint8Array(cleanHex.length / 2);
    for (let i = 0; i < cleanHex.length; i += 2) {
        bytes[i / 2] = parseInt(cleanHex.slice(i, i + 2), 16);
    }
    return bytes;
}

/**
 * Convert Uint8Array to hex string
 * @param {Uint8Array} bytes - Bytes to encode
 * @returns {string} Hex string with 0x prefix
 */
export function toHex(bytes) {
    return '0x' + Array.from(bytes)
        .map(b => b.toString(16).padStart(2, '0'))
        .join('');
}
