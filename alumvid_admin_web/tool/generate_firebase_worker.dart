import 'dart:convert';
import 'dart:io';
void main(List<String> args) {
 final config = args.isEmpty ? Platform.environment : Map<String,dynamic>.from(jsonDecode(File(args.single).readAsStringSync()) as Map);
 const fields={'apiKey':'FIREBASE_API_KEY','appId':'FIREBASE_APP_ID','projectId':'FIREBASE_PROJECT_ID','messagingSenderId':'FIREBASE_MESSAGING_SENDER_ID','authDomain':'FIREBASE_AUTH_DOMAIN','storageBucket':'FIREBASE_STORAGE_BUCKET'};
 final values={for(final entry in fields.entries)entry.key: config[entry.value]??''};
 final js='''// Generated client configuration; contains no server credentials.
const config = ${jsonEncode(values)};
// Registered BEFORE the Firebase SDK so a click opens the notice's own destination
// (the SDK would otherwise swallow clicks that carry no absolute HTTPS link).
self.addEventListener('notificationclick', (event) => {
  event.stopImmediatePropagation();
  event.notification.close();
  const raw = event.notification.data || {};
  const payload = raw.FCM_MSG || raw;
  const data = Object.assign({}, payload.data || {});
  data.link = data.link || '/notificaciones';
  event.waitUntil(clients.matchAll({type:'window',includeUncontrolled:true}).then(async (windows) => {
    const existing=windows.find(w => new URL(w.url).origin === self.location.origin);
    if(existing){
      await existing.focus();
      existing.postMessage({type:'alumvid-aviso', data});
      return;
    }
    const query = new URLSearchParams({aviso: data.link});
    if (data.notificationId) query.set('avisoId', data.notificationId);
    return clients.openWindow('/?' + query.toString());
  }));
});
if (config.apiKey && config.appId && config.projectId && config.messagingSenderId) {
  importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
  importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');
  firebase.initializeApp(config);
  firebase.messaging();
}
''';
 File('web/firebase-messaging-sw.js').writeAsStringSync(js);
 stdout.writeln('Firebase service worker generated (client configuration only).');
}
