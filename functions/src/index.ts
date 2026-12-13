/**
 * Tayfa — Cloud Functions giriş noktası
 * Bölge: europe-west1 (KVKK veri yerelleşmesi için AB)
 */

import * as admin from 'firebase-admin';
admin.initializeApp();
admin.firestore().settings({ ignoreUndefinedProperties: true });

export * from './callables';
export * from './triggers';
export * from './scheduled';
