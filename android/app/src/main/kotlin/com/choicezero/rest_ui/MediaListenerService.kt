package com.choicezero.rest_ui

import android.service.notification.NotificationListenerService

/**
 * Exists only so the user can grant "Notification access", which Android
 * requires before an app may read other apps' media sessions.
 */
class MediaListenerService : NotificationListenerService()
