/**
 * Walrus Download Service
 * Handles downloading and parsing encrypted packages from Walrus storage
 */

import { getSuiClient } from './seal-encryption.js';
import { WalrusClient } from '@mysten/walrus';
import { CONFIG } from '../config/constants.js';

/**
 * Download and parse an encrypted package from Walrus
 * @param {string} objectId - The Walrus blob object ID (0x...)
 * @returns {Promise<Object>} The parsed encrypted package
 */
export async function downloadEncryptedFromWalrus(objectId) {
    if (!objectId.startsWith('0x')) {
        throw new Error('Invalid object ID format. Expected 0x...');
    }

    const url = `${CONFIG.WALRUS.AGGREGATOR}/v1/blobs/by-object-id/${objectId}`;

    try {
        const controller = new AbortController();
        const timeoutId = setTimeout(() => controller.abort(), 30000);
        const response = await fetch(url, { signal: controller.signal }).finally(() => clearTimeout(timeoutId));

        if (!response.ok) {
            if (response.status === 404) {
                throw new Error('File not found. It may have expired or the ID is invalid.');
            }
            throw new Error(`Failed to fetch blob: ${response.status} ${response.statusText}`);
        }

        const content = await response.text();

        // Parse as JSON
        let encryptedPackage;
        try {
            encryptedPackage = JSON.parse(content);
        } catch (parseError) {
            throw new Error('File content is not valid JSON. This may not be a Turnstile file.');
        }

        // Validate it's a seal-encrypted package
        if (!encryptedPackage.version || !encryptedPackage.payStationId ||
            !encryptedPackage.encryptedFile || !encryptedPackage.encryptedKey || !encryptedPackage.iv) {
            throw new Error('Invalid file format. Missing required fields.');
        }

        return encryptedPackage;

    } catch (error) {
        if (error.name === 'AbortError') {
            throw new Error('Download timed out. The Walrus aggregator may be unreachable.');
        }
        throw error;
    }
}

/**
 * Get blob metadata from the Sui blockchain
 * @param {string} objectId - Blob object ID
 * @returns {Promise<Object>} Blob metadata including owner, expiry, and attributes
 */
export async function getBlobMetadata(objectId) {
    try {
        const client = getSuiClient();

        // Get object details
        const object = await client.getObject({
            id: objectId,
            options: {
                showContent: true,
                showType: true,
                showOwner: true,
            }
        });

        if (!object || !object.data) {
            throw new Error('Blob object not found');
        }

        const content = object.data.content;
        let expiryEpoch = null;
        let blobId = null;

        if (content && content.dataType === 'moveObject' && content.fields) {
            const fields = content.fields;

            if (fields.storage && fields.storage.fields) {
                expiryEpoch = fields.storage.fields.end_epoch || fields.storage.fields.endEpoch;
            }

            blobId = fields.blob_id || fields.blobId || fields.id;
        }

        // Get attributes from dynamic fields
        const attributes = await getBlobAttributes(objectId, client);

        return {
            objectId,
            expiryEpoch,
            blobId,
            owner: object.data.owner,
            attributes,
            isEncrypted: attributes[CONFIG.WALRUS.ENCRYPTED_ATTRIBUTE] === 'true',
            payStationId: attributes[CONFIG.WALRUS.PAY_STATION_ATTRIBUTE] || null,
        };

    } catch (error) {
        return {
            objectId,
            expiryEpoch: null,
            blobId: null,
            error: error.message,
        };
    }
}

/**
 * Get attributes from blob dynamic fields
 * @param {string} objectId - Blob object ID
 * @param {SuiClient} client - Sui client instance
 * @returns {Promise<Object>} Key-value map of attributes
 */
async function getBlobAttributes(objectId, client) {
    const attributes = {};

    try {
        const dynamicFields = await client.getDynamicFields({
            parentId: objectId,
        });

        if (!dynamicFields || !dynamicFields.data) {
            return attributes;
        }

        for (const field of dynamicFields.data) {
            let fieldName = field.name?.value;
            if (Array.isArray(fieldName)) {
                fieldName = String.fromCharCode(...fieldName);
            } else {
                fieldName = field.name?.value || field.name;
            }

            if (fieldName === 'metadata') {
                const metadataObject = await client.getDynamicFieldObject({
                    parentId: objectId,
                    name: field.name,
                });

                const metadataFields = metadataObject?.data?.content?.fields?.value?.fields;

                if (metadataFields && metadataFields.metadata) {
                    const contents = metadataFields.metadata.fields?.contents;

                    if (Array.isArray(contents)) {
                        for (const entry of contents) {
                            const key = entry.fields?.key || entry.key;
                            const value = entry.fields?.value || entry.value;
                            attributes[key] = value;
                        }
                    }
                }
            }
        }
    } catch (error) {
        // attributes fetch failed; return partial results
    }

    return attributes;
}

// Epoch cache (60s TTL to avoid repeated WalrusClient creation)
let _cachedEpoch = null;
let _cachedEpochAt = 0;
const EPOCH_CACHE_TTL = 60000;

/**
 * Get current Walrus epoch (cached for 60s)
 * @returns {Promise<number>} Current epoch number
 */
export async function getCurrentEpoch() {
    if (_cachedEpoch !== null && Date.now() - _cachedEpochAt < EPOCH_CACHE_TTL) {
        return _cachedEpoch;
    }
    try {
        const walrusClient = new WalrusClient({
            network: CONFIG.WALRUS.NETWORK,
            suiRpcUrl: CONFIG.RPC_URL,
        });

        const systemState = await walrusClient.systemState();
        _cachedEpoch = systemState?.committee?.epoch || 0;
        _cachedEpochAt = Date.now();
        return _cachedEpoch;
    } catch (error) {
        console.warn('Could not fetch current epoch:', error);
        return _cachedEpoch || 0;
    }
}

/**
 * Get all seal-encrypted Walrus blobs owned by an address
 * @param {string} ownerAddress - Wallet address
 * @returns {Promise<Array>} Array of encrypted blob objects
 */
export async function getUserEncryptedBlobs(ownerAddress) {
    try {
        const client = getSuiClient();
        const currentEpoch = await getCurrentEpoch();

        // Query all Walrus blob objects owned by address
        let allObjects = [];
        let cursor = null;
        let hasNextPage = true;

        while (hasNextPage) {
            const result = await client.getOwnedObjects({
                owner: ownerAddress,
                filter: {
                    StructType: CONFIG.WALRUS.BLOB_TYPE,
                },
                options: {
                    showContent: true,
                    showType: true,
                    showPreviousTransaction: true,
                },
                limit: 50,
                cursor: cursor,
            });

            if (result.data) {
                allObjects = allObjects.concat(result.data);
            }

            hasNextPage = result.hasNextPage;
            cursor = result.nextCursor;
        }

        // Filter to valid, non-expired candidates
        const candidates = [];
        for (const item of allObjects) {
            const object = item.data;
            if (!object || object.content?.dataType !== 'moveObject') {
                continue;
            }

            const fields = object.content.fields;
            let expiryEpoch = null;
            let blobId = null;

            if (fields.storage && fields.storage.fields) {
                expiryEpoch = parseInt(fields.storage.fields.end_epoch || fields.storage.fields.endEpoch);
            }
            blobId = fields.blob_id || fields.blobId;

            if (expiryEpoch && expiryEpoch <= currentEpoch) {
                continue;
            }

            candidates.push({ object, expiryEpoch, blobId });
        }

        // Batch-fetch dynamic fields (parallel, 5 at a time)
        const BATCH_SIZE = 5;
        const dynamicFieldResults = [];
        for (let i = 0; i < candidates.length; i += BATCH_SIZE) {
            const batch = candidates.slice(i, i + BATCH_SIZE);
            const results = await Promise.all(
                batch.map(c =>
                    client.getDynamicFields({ parentId: c.object.objectId })
                        .catch(() => ({ data: [] }))
                )
            );
            dynamicFieldResults.push(...results);
        }

        // Collect metadata field objectIds for batch fetch
        const metadataFieldMap = new Map();
        const metadataObjectIds = [];
        for (let i = 0; i < candidates.length; i++) {
            const fields = dynamicFieldResults[i]?.data || [];
            for (const field of fields) {
                let fieldName = field.name?.value;
                if (Array.isArray(fieldName)) {
                    fieldName = String.fromCharCode(...fieldName);
                } else {
                    fieldName = field.name?.value || field.name;
                }
                if (fieldName === 'metadata' && field.objectId) {
                    metadataFieldMap.set(field.objectId, i);
                    metadataObjectIds.push(field.objectId);
                }
            }
        }

        // Batch-fetch all metadata objects at once with multiGetObjects
        const allAttributes = candidates.map(() => ({}));
        if (metadataObjectIds.length > 0) {
            try {
                for (let i = 0; i < metadataObjectIds.length; i += 50) {
                    const batch = metadataObjectIds.slice(i, i + 50);
                    const objects = await client.multiGetObjects({
                        ids: batch,
                        options: { showContent: true },
                    });
                    for (let j = 0; j < batch.length; j++) {
                        const obj = objects[j];
                        const candidateIdx = metadataFieldMap.get(batch[j]);
                        if (candidateIdx === undefined || !obj?.data?.content) continue;

                        const metadataFields = obj.data.content.fields?.value?.fields;
                        if (metadataFields && metadataFields.metadata) {
                            const contents = metadataFields.metadata.fields?.contents;
                            if (Array.isArray(contents)) {
                                for (const entry of contents) {
                                    const key = entry.fields?.key || entry.key;
                                    const value = entry.fields?.value || entry.value;
                                    allAttributes[candidateIdx][key] = value;
                                }
                            }
                        }
                    }
                }
            } catch (error) {
                // batch metadata fetch failed; continue with partial data
            }
        }

        // Build encrypted blob list from batch results
        const encryptedBlobs = [];
        for (let i = 0; i < candidates.length; i++) {
            const attributes = allAttributes[i];
            if (attributes[CONFIG.WALRUS.ENCRYPTED_ATTRIBUTE] !== 'true') {
                continue;
            }

            const c = candidates[i];
            encryptedBlobs.push({
                objectId: c.object.objectId,
                blobId: c.blobId,
                expiryEpoch: c.expiryEpoch,
                payStationId: attributes[CONFIG.WALRUS.PAY_STATION_ATTRIBUTE] || null,
                version: attributes[CONFIG.WALRUS.VERSION_ATTRIBUTE] || '2.0',
                previousTransaction: c.object.previousTransaction || null,
                createdAt: null,
            });
        }

        // Batch-fetch transaction timestamps for creation dates
        const digests = encryptedBlobs
            .map(b => b.previousTransaction)
            .filter(Boolean);

        if (digests.length > 0) {
            try {
                const txBlocks = await client.multiGetTransactionBlocks({
                    digests,
                    options: { showInput: false, showEffects: false },
                });

                const timestampByDigest = {};
                for (const tx of txBlocks) {
                    if (tx && tx.digest && tx.timestampMs) {
                        timestampByDigest[tx.digest] = parseInt(tx.timestampMs);
                    }
                }

                for (const blob of encryptedBlobs) {
                    if (blob.previousTransaction && timestampByDigest[blob.previousTransaction]) {
                        blob.createdAt = timestampByDigest[blob.previousTransaction];
                    }
                }
            } catch (e) {
                console.warn('Could not fetch transaction timestamps:', e);
            }
        }

        // Sort by creation date, newest first
        encryptedBlobs.sort((a, b) => (b.createdAt || 0) - (a.createdAt || 0));

        return encryptedBlobs;

    } catch (error) {
        return [];
    }
}

/**
 * Truncate an object ID for display
 * @param {string} objectId - Full object ID
 * @returns {string} Truncated ID (e.g., "0x123...abc")
 */
export function truncateObjectId(objectId) {
    if (!objectId || objectId.length < 20) {
        return objectId;
    }
    return `${objectId.slice(0, 6)}...${objectId.slice(-4)}`;
}
