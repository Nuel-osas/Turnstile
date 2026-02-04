/**
 * Key Cache Management
 * 
 * TWO-LEVEL CACHING STRATEGY:
 * 
 * 1. IBE User Secret Keys (USK) Cache - Handled by Seal SDK internally
 *    - These are the "derived keys" returned from Seal servers
 *    - Reusable across ALL files encrypted for the same pay station
 *    - Keyed by: full_id = hash(packageId + objectId)
 *    - The Seal SDK automatically caches these after first fetch
 * 
 * 2. Symmetric AES Keys Cache - Managed here in localStorage
 *    - These are the per-file encryption keys
 *    - Each encrypted file has its own unique AES-256 key
 *    - Keyed by: payStationId + encryptedKey fingerprint
 *    - This cache stores the decrypted AES keys
 * 
 * PERFORMANCE BENEFIT:
 * - Without caching: Every decryption = Seal server query + AES decryption
 * - With USK cache (SDK): Second+ files = No Seal query, just local IBE decrypt + AES decrypt
 * - With both caches: Second+ decrypt of same file = No Seal query, no IBE, just AES decrypt
 */

const CACHE_KEY_PREFIX = 'seal-key-cache-';

/**
 * Generate cache key from station ID and encrypted key
 * @param {string} stationId - Pay station ID
 * @param {string} encryptedKeyBase64 - Base64-encoded encrypted key
 * @returns {string} Cache key
 */
function getCacheKey(stationId, encryptedKeyBase64) {
    // Use first 16 chars of encrypted key as identifier (to handle key rotation)
    const keyFingerprint = encryptedKeyBase64.substring(0, 16);
    return `${CACHE_KEY_PREFIX}${stationId}-${keyFingerprint}`;
}

/**
 * Cache a decrypted symmetric key
 * @param {string} stationId - Pay station ID
 * @param {string} encryptedKeyBase64 - Base64-encoded encrypted key
 * @param {Uint8Array} symmetricKeyBytes - Decrypted symmetric key bytes
 */
export function cacheSymmetricKey(stationId, encryptedKeyBase64, symmetricKeyBytes) {
    try {
        const cacheKey = getCacheKey(stationId, encryptedKeyBase64);
        const cacheEntry = {
            stationId,
            keyFingerprint: encryptedKeyBase64.substring(0, 16),
            symmetricKey: Array.from(symmetricKeyBytes), // Convert to array for JSON storage
            cachedAt: Date.now(),
        };
        localStorage.setItem(cacheKey, JSON.stringify(cacheEntry));
    } catch (error) {
        // silently ignore cache write failures
    }
}

/**
 * Retrieve cached symmetric key
 * @param {string} stationId - Pay station ID
 * @param {string} encryptedKeyBase64 - Base64-encoded encrypted key
 * @returns {Uint8Array|null} Cached symmetric key bytes or null if not found
 */
export function getCachedSymmetricKey(stationId, encryptedKeyBase64) {
    try {
        const cacheKey = getCacheKey(stationId, encryptedKeyBase64);
        const cached = localStorage.getItem(cacheKey);
        
        if (!cached) {
            return null;
        }
        
        const cacheEntry = JSON.parse(cached);
        return new Uint8Array(cacheEntry.symmetricKey);
    } catch (error) {
        // silently fall back to null on cache read failure
        return null;
    }
}

/**
 * Get all cached keys
 * @returns {Array} Array of cache entries
 */
export function getAllCachedKeys() {
    const cachedKeys = [];
    
    for (let i = 0; i < localStorage.length; i++) {
        const key = localStorage.key(i);
        if (key && key.startsWith(CACHE_KEY_PREFIX)) {
            try {
                const entry = JSON.parse(localStorage.getItem(key));
                cachedKeys.push({
                    cacheKey: key,
                    ...entry,
                });
            } catch (error) {
                // skip unparseable cache entries
            }
        }
    }
    
    // Sort by cached date (newest first)
    cachedKeys.sort((a, b) => b.cachedAt - a.cachedAt);
    
    return cachedKeys;
}

/**
 * Remove a specific cached key
 * @param {string} cacheKey - Cache key to remove
 */
export function removeCachedKey(cacheKey) {
    localStorage.removeItem(cacheKey);
}

/**
 * Purge all cached keys
 * @returns {number} Number of keys purged
 */
export function purgeAllCachedKeys() {
    let count = 0;
    const keysToRemove = [];
    
    for (let i = 0; i < localStorage.length; i++) {
        const key = localStorage.key(i);
        if (key && key.startsWith(CACHE_KEY_PREFIX)) {
            keysToRemove.push(key);
        }
    }
    
    keysToRemove.forEach(key => {
        localStorage.removeItem(key);
        count++;
    });

    return count;
}

/**
 * Get cache statistics
 * @returns {Object} Cache stats
 */
export function getCacheStats() {
    const keys = getAllCachedKeys();
    const totalSize = keys.reduce((sum, entry) => {
        return sum + (entry.symmetricKey ? entry.symmetricKey.length : 0);
    }, 0);
    
    return {
        count: keys.length,
        totalSize,
        oldestCache: keys.length > 0 ? keys[keys.length - 1].cachedAt : null,
        newestCache: keys.length > 0 ? keys[0].cachedAt : null,
    };
}
