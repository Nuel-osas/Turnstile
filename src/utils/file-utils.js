/**
 * File Utilities
 * Handle file reading, downloading, and validation
 */

import { CONFIG } from '../config/constants.js';

/**
 * Read file as ArrayBuffer
 * @param {File} file - File object
 * @returns {Promise<ArrayBuffer>}
 */
export function readFileAsArrayBuffer(file) {
    return new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result);
        reader.onerror = () => reject(reader.error);
        reader.readAsArrayBuffer(file);
    });
}

/**
 * Read file as text
 * @param {File} file - File object
 * @returns {Promise<string>}
 */
export function readFileAsText(file) {
    return new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(reader.result);
        reader.onerror = () => reject(reader.error);
        reader.readAsText(file);
    });
}

/**
 * Validate file size
 * @param {File} file - File object
 * @returns {boolean} True if valid
 */
export function validateFileSize(file) {
    if (file.size > CONFIG.MAX_FILE_SIZE) {
        throw new Error(`File too large. Maximum size is ${CONFIG.MAX_FILE_SIZE / (1024 * 1024)}MB`);
    }
    return true;
}

/**
 * Download data as file
 * @param {Blob|ArrayBuffer} data - Data to download
 * @param {string} filename - Filename
 * @param {string} mimeType - MIME type (optional)
 */
export function downloadFile(data, filename, mimeType = 'application/octet-stream') {
    const blob = data instanceof Blob ? data : new Blob([data], { type: mimeType });
    const url = URL.createObjectURL(blob);
    
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    
    URL.revokeObjectURL(url);
}

/**
 * Format bytes to human-readable string
 * @param {number} bytes - Number of bytes
 * @returns {string} Formatted string
 */
export function formatBytes(bytes) {
    if (bytes === 0) return '0 Bytes';
    
    const k = 1024;
    const sizes = ['Bytes', 'KB', 'MB', 'GB'];
    const i = Math.floor(Math.log(bytes) / Math.log(k));
    
    return Math.round((bytes / Math.pow(k, i)) * 100) / 100 + ' ' + sizes[i];
}

/**
 * Format a timestamp as a relative or absolute date
 * @param {number} timestampMs - Unix timestamp in milliseconds
 * @returns {string} Formatted date string
 */
export function formatDate(timestampMs) {
    if (!timestampMs) return '';
    const date = new Date(timestampMs);
    const now = Date.now();
    const diffMs = now - timestampMs;
    const diffMins = Math.floor(diffMs / 60000);
    const diffHours = Math.floor(diffMs / 3600000);
    const diffDays = Math.floor(diffMs / 86400000);

    if (diffMins < 1) return 'just now';
    if (diffMins < 60) return `${diffMins}m ago`;
    if (diffHours < 24) return `${diffHours}h ago`;
    if (diffDays < 7) return `${diffDays}d ago`;

    return date.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' });
}

/**
 * Format SUI amount (MIST to SUI)
 * @param {string|number} mist - Amount in MIST
 * @returns {string} Amount in SUI
 */
export function formatSUI(mist) {
    const sui = Number(mist) / 1_000_000_000;
    return sui.toFixed(4);
}

/**
 * Convert SUI to MIST
 * @param {string|number} sui - Amount in SUI
 * @returns {string} Amount in MIST
 */
export function suiToMist(sui) {
    return String(Math.floor(Number(sui) * 1_000_000_000));
}

/**
 * Truncate address for display
 * @param {string} address - Full address
 * @param {number} startChars - Characters to show at start
 * @param {number} endChars - Characters to show at end
 * @returns {string} Truncated address
 */
export function truncateAddress(address, startChars = 6, endChars = 4) {
    if (!address) return '';
    if (address.length <= startChars + endChars) return address;
    return `${address.slice(0, startChars)}...${address.slice(-endChars)}`;
}

/**
 * Copy text to clipboard
 * @param {string} text - Text to copy
 */
export async function copyToClipboard(text) {
    try {
        await navigator.clipboard.writeText(text);
        return true;
    } catch (error) {
        console.error('Failed to copy to clipboard:', error);
        return false;
    }
}

const COPY_ICON_SVG = '<svg class="copy-icon" viewBox="0 0 16 16" width="14" height="14" fill="currentColor"><path d="M4 2a2 2 0 0 1 2-2h6a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V2zm2-1a1 1 0 0 0-1 1v8a1 1 0 0 0 1 1h6a1 1 0 0 0 1-1V2a1 1 0 0 0-1-1H6zM2 5a1 1 0 0 0-1 1v8a1 1 0 0 0 1 1h6a1 1 0 0 0 1-1v-1h1v1a2 2 0 0 1-2 2H2a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h1v1H2z"/></svg>';

/**
 * Generate HTML for a clickable copyable ID element
 * @param {string} fullId - The full ID to copy on click
 * @param {string} [displayText] - Truncated text to show (defaults to truncateAddress(fullId))
 * @returns {string} HTML string
 */
export function copyableId(fullId, displayText) {
    const display = displayText || truncateAddress(fullId);
    return `<span class="copyable" data-copy-value="${fullId}" title="Click to copy">${display}${COPY_ICON_SVG}</span>`;
}

/**
 * Set up global click handler for .copyable elements (call once at init)
 */
export function initCopyableClickHandler() {
    document.addEventListener('click', async (e) => {
        const el = e.target.closest('.copyable');
        if (!el) return;

        const value = el.dataset.copyValue;
        if (!value) return;

        const success = await copyToClipboard(value);
        if (success) {
            const original = el.innerHTML;
            el.classList.add('copied');
            el.textContent = 'Copied!';
            setTimeout(() => {
                el.innerHTML = original;
                el.classList.remove('copied');
            }, 1500);
        }
    });
}
