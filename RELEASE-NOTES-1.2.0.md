# Redmine Form Sections 1.2.0

**Brouillon pour validation / Draft for review**

## Français

### Nouveautés

- Organisez les champs personnalisés en lignes comptant une à quatre cellules dans les vues de création, de modification et de consultation. Les cellules laissées libres préservent la position des autres champs. La grille s’adapte à la largeur disponible tout en conservant l’ordre des champs.
- Insérez une section à l’emplacement voulu avec **+**. Placez les champs par glisser-déposer ou avec le dialogue de positionnement, puis réordonnez les lignes avec leurs commandes. Sur écran large, le panneau « Champs non classés » reste accessible pendant le défilement.
- Les champs pleine largeur restent définis dans Redmine et s’affichent sous la grille de leur section.

### Mise à jour depuis la 1.1.0

Chaque disposition reste configurée par tracker, et le module s’active par projet. La mise à jour ne nécessite aucune migration du schéma de la base. Les configurations `left/right` continuent de s’appliquer aux tickets.

Pour modifier un tracker historique dans l’éditeur, ouvrez **Administration > Plugins > Redmine Form Sections > Configurer**, puis **Convertir les dispositions historiques**. La confirmation indique les trackers concernés et permet d’exporter le YAML original. En une opération, la conversion remplace toutes les sections historiques `left/right` enregistrées par leur équivalent au format `rows`. Les sections déjà au format `rows` conservent leur disposition. Elle peut reformater le YAML et supprimer ses commentaires.

Conservez l’export d’origine. Si vous devez revenir en 1.1.0 après avoir enregistré des sections `rows`, restaurez d’abord un YAML entièrement compatible avec la 1.1.0, puis remplacez les fichiers du plugin et redémarrez Redmine. La [documentation française](README.fr.md#retour-arrière-vers-la-110) détaille ce parcours.

### Validation

Sur Redmine 7.0.3, 51 tests Ruby/Rails totalisant 858 assertions et les deux suites JavaScript ont réussi. Les recettes navigateur ont notamment couvert l’éditeur, les vues du ticket et le changement de statut en modification. Des recettes ciblées ont également vérifié la conversion, l’éditeur et les vues du ticket sous Redmine 4.1.2.

## English

### What’s new

- Organize custom fields in rows with one to four columns when creating, editing, and viewing issues. Empty cells preserve the positions of other fields. The grid adapts to the available width while preserving field order.
- Insert a section where you need it with **+**. Place fields by drag and drop or with the positioning dialog, then use the row controls to reorder the rows. On wide screens, the Unclassified fields panel stays available while scrolling.
- Full-width fields still use Redmine’s native setting and appear below their section’s grid.

### Upgrading from 1.1.0

Layouts are still configured per tracker, and the module is enabled per project. The upgrade requires no database schema migration. Existing `left/right` layouts continue to apply to issues.

To edit a tracker with a historical layout, go to **Administration > Plugins > Redmine Form Sections > Configure**, then choose **Convert historical layouts**. The confirmation page lists the affected trackers and lets you export the original YAML. In one operation, conversion replaces every saved historical `left/right` section with its `rows` equivalent. Sections already in `rows` keep their layout. It may reformat the YAML and remove comments.

Keep the original export. To roll back to 1.1.0 after saving any `rows` sections, first restore YAML that is fully compatible with 1.1.0, then replace the plugin files and restart Redmine. See the [English documentation](README.md#rollback-to-110) for the full procedure.

### Validation

On Redmine 7.0.3, all 51 Ruby/Rails tests with 858 assertions and both JavaScript suites passed. Browser checks included the editor, issue views, and changing the status while editing an issue. Targeted checks on Redmine 4.1.2 also covered conversion, the editor, and issue views.
