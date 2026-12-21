# Lumio

Reseau social de messagerie et de videos (Flutter + Supabase).

## Mettre le projet sur GitHub

1. Sur github.com : New repository, nom `lumio`, sans README.
2. Dans le dossier du projet :

```bash
git init
git add .
git commit -m "Etape 1 : base, theme, authentification"
git branch -M main
git remote add origin https://github.com/VOTRE_NOM/lumio.git
git push -u origin main
```

## Obtenir l'APK

Onglet **Actions** du depot -> workflow **Build APK** -> dernier run -> **Artifacts** -> `lumio-apk`.
Le fichier `app-release.apk` s'installe sur un telephone Android (autoriser les sources inconnues).

## Reglages Supabase requis (Dashboard)

Authentication -> Emails (templates) :
- **Confirm signup** : afficher `{{ .Token }}` (code a 6 chiffres) au lieu du lien.
- **Reset password** : idem avec `{{ .Token }}`.
