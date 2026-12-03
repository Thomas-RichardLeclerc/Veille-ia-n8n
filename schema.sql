-- Schéma de la base de la veille IA
-- Usage : sqlite3 veille.db < schema.sql

CREATE TABLE sources (
  id INTEGER PRIMARY KEY,
  nom TEXT,
  url_flux TEXT
);

CREATE TABLE articles (
  id INTEGER PRIMARY KEY,
  titre TEXT,
  url TEXT UNIQUE,
  source_id INTEGER,
  date_publication TEXT,
  date_recuperation TEXT DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (source_id) REFERENCES sources(id)
);

-- Les noms doivent être identiques à ceux du nœud « Liste des sources » du
-- workflow : c'est sur le nom que l'article est rattaché à sa source.
INSERT INTO sources (nom, url_flux) VALUES
  ('Frandroid', 'https://www.frandroid.com/culture-tech/intelligence-artificielle/feed'),
  ('Les Numériques', 'https://www.lesnumeriques.com/intelligence-artificielle/rss.xml');
