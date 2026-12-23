# send-push

Fonction Edge deployee sur le projet Supabase (verify_jwt = false).
Elle est appelee par les triggers `messages_push` et `notifications_push`
et envoie les notifications via Firebase Cloud Messaging (API HTTP v1).

Secret requis (Supabase -> Edge Functions -> Secrets) :
- `FCM_SERVICE_ACCOUNT` : contenu complet du fichier JSON de compte de service Firebase.

Sans ce secret, la fonction ne fait rien (l'application continue de marcher normalement).
Chaque message / notification n'est envoye qu'une seule fois (colonne `push_sent`).
