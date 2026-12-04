# Veille IA automatisée

Un workflow n8n qui lit des flux RSS chaque matin, filtre les articles pertinents, les fait résumer par un modèle de langage et envoie le digest sur Discord.

![Exemple de digest reçu sur Discord](docs/digest-discord.png)

## Architecture

Les libellés du schéma sont les noms réels des nœuds dans n8n.

```mermaid
flowchart TD
    A1[Déclencheur 7h] --> B[Liste des sources]
    A2[Déclencheur manuel] --> B
    B --> C[Lecture RSS]
    C --> M[Ligne de digest]
    M --> D[Filtre date]
    D --> E[Filtre pertinence]
    E --> N[Déduplication]
    N -.- S[(veille.db)]
    N --> F[Regroupement]
    F --> P[Corps du message]
    P --> G[Résumé IA]
    G --> H[Envoi Discord]
    C -. en cas d'erreur .-> I[Alerte source]
    style I fill:#ffe0cc,stroke:#cc6600
```

## Fonctionnement

Chaque matin à 7h, le workflow lit deux flux RSS d'actualité tech. Les articles passent par deux filtres successifs : d'abord la date, pour écarter ce qui a plus de sept jours, puis la pertinence, pour ne garder que ce qui relève de l'intelligence artificielle.

Les articles retenus passent ensuite par une base SQLite locale. Chaque article est inséré avec son URL ; une contrainte d'unicité sur cette colonne fait que la base refuse d'elle-même un article déjà connu. Seuls les articles réellement insérés poursuivent leur chemin : un article déjà traité s'arrête là, sans appel au modèle de langage ni message Discord.

Les nouveaux articles sont regroupés en un seul bloc de texte, envoyé à un modèle de langage qui produit un paragraphe de tendance et sélectionne trois articles à lire. Le résultat part sur un salon Discord via un webhook.

Si une source ne répond pas, le workflow ne s'arrête pas : les autres sources continuent leur chemin, et un message d'alerte signale la source défaillante.

## Choix techniques

**Les sources sont des données, pas des nœuds.**
Plutôt qu'un nœud de lecture RSS par source, un nœud de code renvoie une liste d'URL que le nœud RSS consomme une par une. Ajouter une source revient à ajouter une ligne, sans toucher à la structure du workflow.

**Envoi via HTTP Request plutôt que le nœud Discord.**
n8n propose un nœud Discord prêt à l'emploi. Construire la requête à la main oblige à comprendre ce qui est réellement envoyé : méthode POST, corps au format JSON, webhook comme destination. Le nœud aurait masqué exactement ce que le projet cherchait à apprendre.

**Deux filtres séparés plutôt qu'une condition unique.**
Le filtre de date et le filtre de pertinence sont deux nœuds distincts. Chacun a une responsabilité unique, ce qui permet de voir combien d'articles chaque étape écarte, et de modifier l'un sans risquer de casser l'autre.

**Gemini en palier gratuit.**
Le modèle est appelé une fois par jour, bien en deçà des quotas gratuits. Les données traitées sont des titres d'articles publics, donc la contrepartie d'usage du palier gratuit est sans conséquence ici.

**Aucun secret dans le dépôt.**
La clé du modèle est stockée dans les credentials chiffrés de n8n. L'URL du webhook Discord est lue depuis une variable d'environnement. Le fichier JSON exporté ne contient que des références, jamais les valeurs.

**SQLite plutôt qu'un serveur de base de données.**
Une base SQLite tient dans un fichier unique, sans serveur à installer ni à maintenir. Pour une veille qui tourne sur une machine personnelle et traite quelques dizaines d'articles par jour, un PostgreSQL serait disproportionné. La contrepartie est qu'un seul programme peut écrire à la fois : il faut fermer l'outil d'administration pendant que le workflow tourne.

**Insertion avant l'appel au modèle, pas après.**
La base est interrogée au plus tôt dans la chaîne, juste après les filtres. Un article déjà connu est écarté avant d'atteindre le modèle de langage, ce qui évite de payer un résumé pour un contenu qui ne sera pas envoyé.

**Pas de colonne pour le résumé.**
Le résumé produit par le modèle porte sur l'ensemble des articles d'une exécution, pas sur chacun d'eux : il n'est rattachable à aucune ligne. Un appel au modèle par article aurait permis de le stocker, au prix d'autant d'appels supplémentaires pour un bénéfice faible. La base assume donc son rôle de mémoire anti-doublons et d'historique ; le résumé vit dans Discord.

## Limites connues

**Exécution locale.** n8n tourne sur une machine personnelle. Si elle est éteinte ou en veille à 7h, l'exécution n'a pas lieu et n'est pas reportée. Un hébergement permanent résoudrait le problème, pour un coût mensuel jugé disproportionné au regard de l'usage.

**Base locale non sauvegardée.** Le fichier de base vit sur la machine personnelle et n'est pas versionné : seul le schéma l'est. Perdre la machine signifie perdre l'historique des articles traités, et la veille renverrait alors des articles déjà envoyés le temps de reconstituer sa mémoire.

**Surveillance partielle des erreurs.** Une source RSS injoignable déclenche une alerte sur Discord. Une panne du modèle de langage ou de l'envoi Discord, en revanche, échoue en silence.

**Résumé à partir des titres.** Le workflow ne lit que les titres et les liens fournis par les flux RSS, pas le contenu des articles. Le résumé reflète donc ce que les titres annoncent, pas ce que les articles contiennent.

## Faire tourner le workflow

Le fichier `workflows/veille.json` ne contient aucun secret. La configuration est donc à recréer localement.

1. **Installer n8n** et le lancer sur `localhost:5678`.
2. **Créer la base** en lançant `sqlite3 veille.db < schema.sql` à la racine du dépôt. Le fichier `veille.db` n'est pas versionné : il se recrée à partir du schéma. Exposer ensuite son chemin complet dans une variable d'environnement nommée `VEILLE_DB` : le dépôt est public, et la base n'est pas au même endroit sur deux machines.
3. **Importer le workflow** depuis l'interface, menu *Import from file*.
4. **Créer une clé d'API Gemini** sur Google AI Studio, et l'enregistrer dans les credentials n8n du nœud correspondant.
5. **Créer un webhook Discord** dans les paramètres du salon de destination, puis exposer son URL dans une variable d'environnement nommée `DISCORD_WEBHOOK`. Les deux variables, `VEILLE_DB` et `DISCORD_WEBHOOK`, doivent être définies avant de démarrer n8n.
6. **Autoriser les accès bloqués par défaut** au démarrage de n8n : `N8N_BLOCK_ENV_ACCESS_IN_NODE=false` pour la lecture des variables d'environnement, et `NODE_FUNCTION_ALLOW_EXTERNAL=sqlite3` pour l'usage du module SQLite dans un nœud de code.
Le module doit être installé au préalable avec `npm install -g sqlite3`.
7. **Publier le workflow** pour que le déclencheur horaire devienne actif. Tant qu'il reste en brouillon, seul le déclenchement manuel fonctionne.
