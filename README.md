# Omnisuite — starter PWA multi-sociétés

Interface responsive de démonstration pour le transport et la logistique. Inclut un portail passagers, espace entreprise par rôle, données de démonstration ouest-africaines, billetterie QR de démonstration, équipe, flotte, abonnement, paramètres de paiement et discussion.

## Démarrer

```bash
npm install
cp .env.example .env
npm run dev
```

Sans variables Supabase, l'application fonctionne en **mode démonstration local**. Le bouton « Espace entreprise » ouvre une session de démonstration. Les données affichées et les actions simulées ne constituent pas un backend de production.

## Connecter Supabase

1. Créez un projet Supabase.
2. Dans SQL Editor, exécutez `supabase/schema.sql`.
3. Copiez l'URL du projet et la clé `anon` dans `.env`.
4. Configurez les fournisseurs d'authentification (email/mot de passe, confirmation d'adresse).
5. Déployez des Edge Functions pour créer une société, inviter un employé, attribuer un rôle et valider les paiements.
6. Configurez les buckets Storage privés et leurs politiques RLS pour les logos, photos de colis, reçus et preuves de livraison.

### Règles de sécurité indispensables

- Ne jamais placer la clé `service_role` dans le frontend.
- L'identité de société doit être dérivée du profil `auth.uid()` côté serveur, jamais d'un `company_id` envoyé par le client.
- Les rôles et changements de rôle doivent être contrôlés par une Edge Function privilégiée.
- Vérifier aussi l'appartenance au tenant dans chaque fonction RPC / Edge Function et webhook.
- Ajouter des tests RLS automatisés avec deux sociétés et plusieurs utilisateurs.
- Le `company_slug` sert à trouver la page d'inscription, mais ne constitue jamais une preuve d'autorisation.
- Le lien d'inscription doit être un jeton d'invitation signé, à usage limité et avec expiration ; le slug seul ne suffit pas.

## Périmètre de cette version

**Inclus dans le starter :** interface responsive, PWA installable, navigation par rôle, tableaux de bord de démonstration, sélecteurs de statut, portail public, aperçu de billet QR, prix FCFA/USD, plans, paramètres pays, discussion UI, file d'attente hors ligne à brancher.

**À intégrer avant production :** vraie création de comptes via Supabase Auth + Edge Functions, synchronisation IndexedDB, carte Leaflet alimentée par GPS réel, géorepérage et alertes serveur, scan caméra réel, signature tactile, stockage photo sécurisé, passerelles Orange Money/Moov/Wave/PayDunya/FedaPay et Visa/Mastercard, webhooks, validation des virements par super_admin, règles d'abonnement et verrouillage serveur.

## Modèle de prix

Le composant de tarification reprend les montants demandés. Le calcul USD est indicatif et utilise un taux de conversion fixe de démonstration (610 XOF/USD) ; remplacez-le par une source de taux validée. La grille de plans 1 à 4 est affichée dans l'interface.

## Déploiement

Le projet peut être déployé sur Vercel, Netlify ou un hébergement statique compatible. Configurez le fallback SPA et les variables d'environnement de production. Le manifeste PWA est fourni par `vite-plugin-pwa`.
