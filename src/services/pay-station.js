/**
 * Pay Station Service
 * Handles pay station creation, querying, payment, and withdrawal operations
 */

import { Transaction } from '@mysten/sui/transactions';
import { CONFIG, MODULES, TYPES } from '../config/constants.js';
import { getSuiClient } from './seal-encryption.js';
import { signAndExecuteTransaction, getCurrentAddress } from '../utils/wallet.js';
import { suiToMist } from '../utils/file-utils.js';

/**
 * Create a new pay station
 * 
 * @param {string} beneficiary - Beneficiary address
 * @param {number} priceInSUI - Price in SUI
 * @returns {Promise<{stationId: string, ticketId: string, digest: string}>} Transaction result
 */
export async function createPayStation(beneficiary, priceInSUI) {
    const suiClient = getSuiClient();
    const priceInMist = suiToMist(priceInSUI);
    
    const tx = new Transaction();
    tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_PAY_ID_CAPABILITY}::create_pay_station`,
        typeArguments: ['0x2::sui::SUI'],
        arguments: [
            tx.pure.address(beneficiary),
            tx.pure.u64(priceInMist),
        ],
    });
    
    const result = await signAndExecuteTransaction(tx, suiClient);
    
    // Extract created object IDs from transaction effects
    const createdObjects = result.effects?.created || [];
    
    // Find station (shared object) and ticket (owned object)
    let stationId = null;
    let ticketId = null;
    
    for (const obj of createdObjects) {
        const objId = obj.reference.objectId;
        // Station is shared, ticket is owned
        if (obj.owner?.Shared) {
            stationId = objId;
        } else if (obj.owner?.AddressOwner) {
            ticketId = objId;
        }
    }
    
    return {
        stationId,
        ticketId,
        digest: result.digest,
    };
}

/**
 * Query user's pay station tickets to find owned stations
 * 
 * @param {string} ownerAddress - Owner address
 * @returns {Promise<Array>} Array of ticket objects with station IDs
 */
export async function queryUserPayStationTickets(ownerAddress) {
    const suiClient = getSuiClient();
    
    const result = await suiClient.getOwnedObjects({
        owner: ownerAddress,
        filter: {
            StructType: TYPES.PAY_STATION_TICKET(CONFIG.PACKAGE_ID),
        },
        options: {
            showContent: true,
        },
    });
    
    const tickets = result.data.map(obj => {
        const content = obj.data?.content;
        if (content?.dataType === 'moveObject') {
            return {
                ticketId: obj.data.objectId,
                stationId: content.fields.station_id,
            };
        }
        return null;
    }).filter(t => t !== null);
    
    return tickets;
}

/**
 * Get pay station details
 * 
 * @param {string} stationId - Station object ID
 * @returns {Promise<Object>} Station details
 */
export async function getPayStationDetails(stationId) {
    const suiClient = getSuiClient();
    
    const obj = await suiClient.getObject({
        id: stationId,
        options: {
            showContent: true,
        },
    });
    
    if (!obj.data || obj.data.content?.dataType !== 'moveObject') {
        throw new Error('Pay station not found');
    }
    
    const fields = obj.data.content.fields;
    
    return {
        stationId: stationId,
        beneficiary: fields.beneficiary,
        amount: fields.amount,
        balance: fields.balance,
        totalPayments: fields.total_payments || '0',
    };
}

/**
 * Pay for access to a pay station
 *
 * Splits the exact payment amount from the gas coin so only the required
 * amount is passed to the contract, not the entire coin balance.
 *
 * @param {string} stationId - Pay station ID
 * @returns {Promise<{capabilityId: string, digest: string}>} Transaction result with capability ID
 */
export async function payForAccess(stationId) {
    const suiClient = getSuiClient();

    // Fetch station price so we split the exact amount
    const station = await getPayStationDetails(stationId);
    const amount = BigInt(station.amount);

    const tx = new Transaction();

    // Split exact payment amount from gas coin
    const [paymentCoin] = tx.splitCoins(tx.gas, [amount]);

    const capability = tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_PAY_ID_CAPABILITY}::pay_for_access`,
        typeArguments: ['0x2::sui::SUI'],
        arguments: [
            tx.object(stationId),
            paymentCoin,
        ],
    });

    // Merge the now-empty payment coin back into gas to avoid dust
    tx.mergeCoins(tx.gas, [paymentCoin]);

    // Transfer capability to sender
    tx.transferObjects([capability], tx.pure.address(getCurrentAddress()));

    const result = await signAndExecuteTransaction(tx, suiClient);
    console.log('payForAccess result:', JSON.stringify(result, null, 2));

    // Extract created capability ID from transaction effects
    const createdObjects = result.effects?.created || [];
    console.log('payForAccess created objects:', JSON.stringify(createdObjects, null, 2));
    const capabilityObj = createdObjects.find(obj => obj.owner?.AddressOwner);
    let capabilityId = capabilityObj?.reference?.objectId;

    // Fallback: query on-chain if effects parsing didn't find the capability
    if (!capabilityId) {
        capabilityId = await findCapabilityForStation(stationId, getCurrentAddress());
    }

    if (!capabilityId) {
        throw new Error('Subscription payment succeeded but capability was not found. Check transaction: ' + result.digest);
    }

    return {
        capabilityId,
        digest: result.digest,
    };
}

/**
 * Query user's capabilities
 * 
 * @param {string} ownerAddress - Owner address
 * @returns {Promise<Array>} Array of capability objects
 */
export async function queryUserCapabilities(ownerAddress) {
    const suiClient = getSuiClient();
    
    const result = await suiClient.getOwnedObjects({
        owner: ownerAddress,
        filter: {
            StructType: TYPES.CAPABILITY(CONFIG.PACKAGE_ID),
        },
        options: {
            showContent: true,
        },
    });
    
    const capabilities = result.data.map(obj => {
        const content = obj.data?.content;
        if (content?.dataType === 'moveObject') {
            return {
                capabilityId: obj.data.objectId,
                forId: content.fields.for_id, // Pay station ID (seal_id)
            };
        }
        return null;
    }).filter(c => c !== null);
    
    return capabilities;
}

/**
 * Check if user owns a capability for a specific pay station
 * 
 * @param {string} stationId - Pay station ID
 * @param {string} ownerAddress - Owner address
 * @returns {Promise<string|null>} Capability ID if found, null otherwise
 */
export async function findCapabilityForStation(stationId, ownerAddress) {
    const capabilities = await queryUserCapabilities(ownerAddress);
    
    // Convert station ID to bytes for comparison
    // The for_id field contains the object ID as bytes
    const stationIdNormalized = stationId.toLowerCase().replace('0x', '');
    
    for (const cap of capabilities) {
        // for_id is stored as array of u8
        const forIdHex = cap.forId.map(b => b.toString(16).padStart(2, '0')).join('');
        
        if (forIdHex === stationIdNormalized) {
            return cap.capabilityId;
        }
    }
    
    return null;
}

/**
 * Withdraw funds from pay station (beneficiary only)
 *
 * @param {string} stationId - Pay station ID
 * @returns {Promise<{digest: string}>} Transaction result
 */
export async function withdrawFunds(stationId) {
    const suiClient = getSuiClient();

    const tx = new Transaction();

    const coin = tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_PAY_ID_CAPABILITY}::withdraw`,
        typeArguments: ['0x2::sui::SUI'],
        arguments: [
            tx.object(stationId),
        ],
    });

    // Transfer withdrawn coin to sender
    tx.transferObjects([coin], tx.pure.address(getCurrentAddress()));

    const result = await signAndExecuteTransaction(tx, suiClient);

    return {
        digest: result.digest,
    };
}

/**
 * Delete a pay station and its ticket (beneficiary only)
 *
 * Consumes both the station and ticket objects. Any remaining balance
 * is transferred to the beneficiary.
 *
 * @param {string} stationId - Pay station object ID
 * @param {string} ticketId - Pay station ticket object ID
 * @returns {Promise<{digest: string}>} Transaction result
 */
export async function deletePayStation(stationId, ticketId) {
    const suiClient = getSuiClient();

    const tx = new Transaction();

    tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_PAY_ID_CAPABILITY}::delete_pay_station`,
        typeArguments: ['0x2::sui::SUI'],
        arguments: [
            tx.object(stationId),
            tx.object(ticketId),
        ],
    });

    const result = await signAndExecuteTransaction(tx, suiClient);

    return {
        digest: result.digest,
    };
}

/**
 * Burn (delete) a subscription capability
 *
 * @param {string} capabilityId - ObjectIdDecryptionCapability object ID
 * @returns {Promise<{digest: string}>} Transaction result
 */
export async function burnCapability(capabilityId) {
    const suiClient = getSuiClient();

    const tx = new Transaction();

    tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_OBJECT_ID_CAPABILITY}::burn_capability`,
        arguments: [
            tx.object(capabilityId),
        ],
    });

    const result = await signAndExecuteTransaction(tx, suiClient);

    return {
        digest: result.digest,
    };
}
