/**
 * Notification System
 * Display success, error, warning, and info messages to users
 */

const NOTIFICATION_DURATION = 5000; // 5 seconds

/**
 * Show a notification
 * @param {string} message - Notification message
 * @param {string} type - Type: 'success', 'error', 'warning', 'info'
 * @param {number} duration - Duration in ms (optional)
 */
export function showNotification(message, type = 'info', duration = NOTIFICATION_DURATION) {
    const container = document.getElementById('notifications');
    if (!container) return;
    
    const notification = document.createElement('div');
    notification.className = `notification ${type}`;
    notification.textContent = message;
    
    container.appendChild(notification);
    
    // Auto-remove after duration
    setTimeout(() => {
        notification.style.opacity = '0';
        setTimeout(() => {
            container.removeChild(notification);
        }, 300);
    }, duration);
}

/**
 * Show success notification
 */
export function showSuccess(message) {
    showNotification(message, 'success');
}

/**
 * Show error notification
 */
export function showError(message) {
    showNotification(message, 'error');
}

/**
 * Show warning notification
 */
export function showWarning(message) {
    showNotification(message, 'warning');
}

/**
 * Show info notification
 */
export function showInfo(message) {
    showNotification(message, 'info');
}
