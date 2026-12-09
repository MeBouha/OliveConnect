# OliveConnect — Script de soutenance (exécution d'abord)

> Mise à jour du 9 décembre 2026.
> Le **replica set n'est plus un manque** : il est implémenté et vérifié.
> - Local : replica set **mono-nœud `rs0`** (PRIMARY), lancé par `deploy/start-oliveconnect.ps1`.
> - Docker : replica set **3 nœuds** (`mongo1`, `mongo2`, `mongo3`) dans `docker-compose.yml`.
> - Vérification : `deploy/replica-status.ps1`.
>
> Tous les noms de fichiers, champs et index ci-dessous sont ceux du code réel.

---

## 0. La phrase de démo (30 secondes)

> « MongoDB ne tourne pas en standalone : c'est un replica set `rs0`. En local, un
> nœud assure le PRIMARY ; dans Docker Compose, trois nœuds `mongo1/2/3` donnent un
> PRIMARY et deux SECONDARY. Le code applicatif ne change pas : le backend se
> connecte avec `?replicaSet=rs0`. Si le PRIMARY tombe, un SECONDARY est élu
> automatiquement, c'est la haute disponibilité, et le driver se reconnecte seul.
> On le prouve avec `rs.status()`, puis un `docker stop mongo1` suivi d'une
> réélection. »

---

## 1. Démo en direct (3–4 min)

### Lancer

```powershell
cd C:\Users\marwe\OliveConnect
powershell -ExecutionPolicy Bypass -File deploy\start-oliveconnect.ps1
```

Ouvre **http://localhost:8088** (nginx). En coulisses :

| Composant | Adresse |
| --- | --- |
| App / nginx | http://localhost:8088 |
| API Spring Boot | http://localhost:8082 |
| MongoDB | 127.0.0.1:27017, replica set `rs0` |

Pré-requis déjà buildés : `backend/target/oliveconnect.jar` et
`frontend/dist/frontend/browser`.

### Parcours à montrer (dans cet ordre)

1. **Login** — `admin@oliveconnect.tn` / `Admin@123`.
   *À dire :* « authentification JWT stateless, BCrypt, rôles `@PreAuthorize` —
   ce n'est pas le sujet, mais ça cadre la démo. »
2. **Dashboard** (`/dashboard`) — KPI calculés côté MongoDB (agrégations).
   *À dire :* « les compteurs ne sont pas calculés en Java, ils viennent de
   pipelines d'agrégation. »
3. **Carte** (`/map`) — 500 vergers, zoom/filtre par zone.
   *À dire :* « seule la bbox visible est demandée ; le serveur fait une requête
   géospatiale `intersects` sur `orchards.geometry`, indexé en `2dsphere`. »
4. **Oliveraies** (`/orchards`) → détail d'un verger.
   *À dire :* « les parcelles `plots` sont **imbriquées** dans le document verger :
   une seule lecture, cohérence atomique. »
5. **Récoltes** (`/harvests`) — filtrer par statut.
   *À dire :* « une récolte **référence** son verger (`orchardId`) et son
   agriculteur (`farmerId`) ; les index composés servent les filtres réels. »
6. **Tournées** (`/tours`) → une tournée avec ses récoltes.
   *À dire :* « la tournée référence des `harvestIds` et `resourceIds` (tableaux
   d'IDs) ; le service vérifie l'existence et le rôle du chef d'équipe. »
7. **Preuve replica set (20 s)** :

```powershell
powershell -ExecutionPolicy Bypass -File deploy\replica-status.ps1
```

Sortie attendue en local :

```
set=rs0 primary=true me=127.0.0.1:27017
  - 127.0.0.1:27017 -> PRIMARY
```

*À dire :* « en local c'est un mono-nœud ; le compose Docker fournit le vrai
3 nœuds pour le failover. »

### Ce que l'audience doit remarquer

- Une seule requête carte ramène des données agrégées rapidement.
- Les objets liés sont tantôt **dans le même document** (`plots`, `geometry`),
  tantôt **reliés par ID** (`harvest.orchardId`, `tour.harvestIds`).
- La base est un **replica set**, pas un `mongod` isolé.

### Chiffres réels à citer

| Donnée | Valeur |
| --- | --- |
| Collections | **11** |
| Index métier (hors `_id`) | **20** |
| Nœuds MongoDB local / Docker | **1 / 3** |
| Jeu de démo | 10 users, 500 vergers, 100 récoltes, 20 tournées, 24 alertes, 13 notifications |

Mesures locales déjà relevées (à re-mesurer le jour J) : carte complète ~356 ms,
viewport ~246 ms, liste des récoltes ~440 ms en moyenne à chaud, via les champs
`rt=` / `urt=` de `deploy/logs/api_access.log`.

---

## 2. Diagramme de classes

Source : `docs/class-diagram.puml` et `docs/class-diagram.png`.

| Classe | Champs clés | Rôle |
| --- | --- | --- |
| `User` | `id`, `email` (unique), `passwordHash`, `fullName`, `phone`, `role`, `active`, `createdAt` | compte + rôle |
| `Orchard` | `id`, `farmerId`, `name`, `geometry` (`GeoJsonPoint`), `areaHa`, `variety`, `plots` (`List<Plot>`), `createdAt` | verger |
| `Plot` | `plotId`, `name`, `areaHa` | parcelle **imbriquée** |
| `GeoJsonPoint` | `type="Point"`, `coordinates[lon, lat]` | value object **imbriqué** |
| `MaturityReading` | `id`, `orchardId`, `level`, `source`, `recordedAt` | série temporelle |
| `Harvest` | `id`, `orchardId`, `farmerId`, `type`, `status`, `requestedDate`, `plannedDate`, `actualHarvestDate`, `quantityKg`, `notes`, `tourId`, `createdAt` | pivot métier |
| `Tour` | `id`, `code` (unique), `plannedDate`, `teamLeaderId`, `status`, `harvestIds[]`, `resourceIds[]`, `createdAt` | tournée |
| `Resource` | `id`, `type`, `name`, `capacity`, `availableFrom`, `availableTo`, `status` | moyen logistique |
| `Press` | `id`, `name`, `location` (`GeoJsonPoint`), `capacityKgPerDay`, `currentLoadKg`, `lastUpdated` | pressoir |
| `PressReceipt` | `id`, `harvestId`, `pressId`, `weightKg`, `qualityGrade`, `receivedAt`, `receivedBy` | réception |
| `Alert` | `id`, `orchardId`, `farmerId`, `type`, `description`, `location` (`GeoJsonPoint`), `status`, `createdAt`, `resolvedAt`, `resolvedBy` | alerte |
| `Notification` | `id`, `userId`, `title`, `message`, `read`, `createdAt`, `relatedEntityId` | notification |
| `ImportLog` | `id`, `source`, `recordsImported`, `recordsRejected`, `startedAt`, `finishedAt`, `status` | journal d'import |

### Relations et cardinalités

| Relation | Cardinalité | Mécanisme |
| --- | --- | --- |
| `User` → `Orchard` | 1 — * | `Orchard.farmerId` (référence) |
| `User` → `Harvest` | 1 — * | `Harvest.farmerId` (référence) |
| `User` → `Alert` | 1 — * | `Alert.farmerId` (référence) |
| `User` → `Tour` | 1 — * | `Tour.teamLeaderId` (référence) |
| `User` → `Notification` | 1 — * | `Notification.userId` (référence) |
| `Orchard` → `Plot` | 1 — * | `Orchard.plots` (**composition / imbrication**) |
| `Orchard` → `MaturityReading` | 1 — * | `MaturityReading.orchardId` (référence) |
| `Orchard` → `Harvest` | 1 — * | `Harvest.orchardId` (référence) |
| `Orchard` → `Alert` | 1 — * | `Alert.orchardId` (référence) |
| `Harvest` ↔ `Tour` | 0..1 — 0..1 | `Harvest.tourId` + `Tour.harvestIds[]` |
| `Tour` → `Harvest` | 1 — 0..30 | `Tour.harvestIds[]` (max 30 vérifié dans `TourService`) |
| `Tour` → `Resource` | 1 — * | `Tour.resourceIds[]` |
| `Harvest` → `PressReceipt` | 1 — 0..1 | `PressReceipt.harvestId` |
| `Press` → `PressReceipt` | 1 — * | `PressReceipt.pressId` |
| `Orchard` / `Alert` / `Press` → `GeoJsonPoint` | value object | champ `geometry` / `location` |

**Phrase à dire :** « En MongoDB il n'y a pas de clé étrangère : les “relations”
sont des IDs stockés dans le document. Seule la composition `Orchard → Plot`
(et les value objects `GeoJsonPoint`) est un vrai lien d'imbrication. »

---

## 3. Schéma de la base (11 collections)

| Collection | Champs principaux | Remarque |
| --- | --- | --- |
| `users` | `_id`, `email`, `passwordHash`, `fullName`, `phone`, `role`, `active`, `createdAt` | `email` unique |
| `orchards` | `_id`, `farmerId`, `name`, `geometry{type, coordinates[lon,lat]}`, `areaHa`, `variety`, `plots[{plotId,name,areaHa}]`, `createdAt` | `geometry` + `plots` imbriqués |
| `maturity_readings` | `_id`, `orchardId`, `level`, `source`, `recordedAt` | série par verger |
| `harvests` | `_id`, `orchardId`, `farmerId`, `type`, `status`, `requestedDate`, `plannedDate`, `actualHarvestDate`, `quantityKg`, `notes`, `tourId`, `createdAt` | pivot métier |
| `tours` | `_id`, `code`, `plannedDate`, `teamLeaderId`, `status`, `harvestIds[]`, `resourceIds[]`, `createdAt` | `code` unique |
| `resources` | `_id`, `type`, `name`, `capacity`, `availableFrom`, `availableTo`, `status` | disponibilité |
| `presses` | `_id`, `name`, `location{type, coordinates}`, `capacityKgPerDay`, `currentLoadKg`, `lastUpdated` | pas d'index geo |
| `press_receipts` | `_id`, `harvestId`, `pressId`, `weightKg`, `qualityGrade`, `receivedAt`, `receivedBy` | document d'association |
| `alerts` | `_id`, `orchardId`, `farmerId`, `type`, `description`, `location{type, coordinates}`, `status`, `createdAt`, `resolvedAt`, `resolvedBy` | statuts `OPEN`, `ACKNOWLEDGED`, `RESOLVED` |
| `notifications` | `_id`, `userId`, `title`, `message`, `read`, `createdAt`, `relatedEntityId` | TTL 90 j |
| `import_logs` | `_id`, `source`, `recordsImported`, `recordsRejected`, `startedAt`, `finishedAt`, `status` | TTL 180 j |

**À dire :** « 11 collections, pas 12 : `Plot` et `GeoJsonPoint` ne sont pas des
collections, ils vivent dans `orchards` / `alerts` / `presses`. »

---

## 4. Imbrication (embedding) — « on met dedans »

| Où | Fichier / champ | Preuve code | Pourquoi |
| --- | --- | --- | --- |
| Parcelles dans le verger | `entity/Orchard.java` → `List<Plot> plots` ; `entity/Plot.java` (POJO sans `@Document`) | `@Builder.Default private List<Plot> plots = new ArrayList<>();` | Peu de parcelles, toujours lues avec le verger → 1 lecture, cohérence atomique. |
| Point GeoJSON | `Orchard.geometry`, `Alert.location`, `Press.location` ; type `entity/GeoJsonPoint.java` | `type`, `coordinates[lon,lat]`, `GeoJsonPoint.of(lon, lat)` | Value object sans identité, format exigé par l'index `2dsphere`. |
| Listes d'IDs dans la tournée | `entity/Tour.java` → `harvestIds`, `resourceIds` | `List<String>` imbriquées | Petit ensemble borné (max 30 récoltes dans `TourService`), pratique pour l'affectation groupée. |

**Nuance à l'oral :** `harvestIds` / `resourceIds` sont **imbriqués** dans le
document `Tour` mais **référencent** d'autres documents. C'est un hybride
imbrication + référence.

---

## 5. Référencement (referencing) — « on pointe par ID »

| Source → cible | Champ | Fichier | Pourquoi |
| --- | --- | --- | --- |
| `Orchard` → `User` | `farmerId` | `Orchard.java` ; `OrchardRepository.findByFarmerId` ; `OrchardService.assertOwner` | L'utilisateur existe indépendamment ; 1 farmer a N vergers. |
| `MaturityReading` → `Orchard` | `orchardId` | `MaturityReading.java` ; `findTopByOrchardIdOrderByRecordedAtDesc` | N lectures par verger : les imbriquer ferait grossir le document sans limite. |
| `Harvest` → `Orchard`, `User`, `Tour` | `orchardId`, `farmerId`, `tourId` | `Harvest.java` ; `findByOrchardId...`, `findByTourId` | Objet métier central, partagé par plusieurs écrans/acteurs. |
| `Tour` → `User`, `Harvest`, `Resource` | `teamLeaderId`, `harvestIds[]`, `resourceIds[]` | `Tour.java` ; `TourService.validateTeamLeader`, `linkHarvests` | Relations N-N et affectations qui changent. |
| `PressReceipt` → `Harvest`, `Press` | `harvestId`, `pressId` | `PressReceipt.java` | Document d'association : une réception lie une récolte à un pressoir. |
| `Alert` → `Orchard`, `User` | `orchardId`, `farmerId` | `Alert.java` | Alerte rattachée mais consultable/filtrée seule. |
| `Notification` → `User` | `userId` (+ `relatedEntityId`) | `Notification.java` ; `findByUserId...` | Boîte par utilisateur, volume élevé, TTL propre. |

**Règle à retenir :** imbriquer si « peu, borné, co-accédé, dépendant » ;
référencer si « beaucoup, partagé, indépendant, interrogé séparément ».

---

## 6. Indexation — liste réelle (20 index métier + `_id`)

Source de vérité au runtime : `backend/src/main/java/tn/oliveconnect/config/MongoIndexConfig.java`.
`application.yml` a `spring.data.mongodb.auto-index-creation: false`, donc les index
sont créés explicitement par `MongoIndexConfig` (`IndexOperations.ensureIndex`).
Les annotations `@Indexed` / `@CompoundIndex` / `@GeoSpatialIndexed` sur les
entités sont le miroir documentaire.

| # | Collection | Index | Type | Requête servie |
| --- | --- | --- | --- | --- |
| 1 | `users` | `email_1` | unique | login / unicité |
| 2 | `orchards` | `geometry_2dsphere` | 2dsphere | carte : `findWithinBBox` (`geometry.intersects(polygon)`) |
| 3 | `orchards` | `farmerId_1` | simple | « mes vergers » + contrôle d'ownership |
| 4 | `maturity_readings` | `orchardId_1_recordedAt_-1` | composé | dernière lecture / historique d'un verger |
| 5 | `harvests` | `farmerId_1_status_1` | composé | listes farmer filtrées par statut |
| 6 | `harvests` | `orchardId_1` | simple | historique par verger |
| 7 | `harvests` | `plannedDate_1` | simple | planification / plages de dates |
| 8 | `harvests` | `status_1` | simple | file par statut |
| 9 | `alerts` | `location_2dsphere` | 2dsphere | alertes géolocalisées |
| 10 | `alerts` | `status_1_createdAt_-1` | composé | file `OPEN`, tri chronologique |
| 11 | `tours` | `code_1` | unique | code tournée unique |
| 12 | `tours` | `plannedDate_1` | simple | planification / plages |
| 13 | `tours` | `status_1` | simple | filtrage par statut |
| 14 | `tours` | `teamLeaderId_1` | simple | tournées d'un chef d'équipe |
| 15 | `resources` | `type_1_status_1` | composé | disponibilité par type + statut |
| 16 | `notifications` | `userId_1_read_1_createdAt_-1` | composé | badge non-lus + liste récente |
| 17 | `notifications` | `createdAt_1` | TTL 90 j (`7776000`) | purge automatique |
| 18 | `press_receipts` | `pressId_1_receivedAt_1` | composé | réceptions par pressoir/date |
| 19 | `press_receipts` | `harvestId_1` | simple | retrouver la réception d'une récolte |
| 20 | `import_logs` | `startedAt_1` | TTL 180 j (`15552000`) | purge des logs d'import |

**Preuve en direct :**

```powershell
mongosh --quiet --eval "const d=db.getSiblingDB('oliveconnect'); d.getCollectionNames().sort().forEach(c=>{ print(c); d.getCollection(c).getIndexes().forEach(i=>print('  '+i.name+' '+JSON.stringify(i.key))); });"
```

**À dire :** « 20 index : 2 uniques (`email`, `code`), 2 géospatiaux `2dsphere`
(`orchards.geometry`, `alerts.location`), 2 TTL (`notifications`, `import_logs`),
et des composés qui suivent les filtres + tris réels. »

---

## 7. Replica set — maintenant implémenté

### 7.1 Ce qui existe réellement

| Environnement | Topologie | Preuve / fichier |
| --- | --- | --- |
| Local Windows | 1 nœud `rs0` → PRIMARY | `deploy/start-oliveconnect.ps1` lance `mongod --replSet rs0` puis `rs.initiate(...)` ; `deploy/replica-status.ps1` |
| Docker Compose | 3 nœuds `rs0` → 1 PRIMARY + 2 SECONDARY | `docker-compose.yml` (`mongo1`, `mongo2`, `mongo3`, `mongo-init`) |
| URI backend local | `mongodb://127.0.0.1:27017/oliveconnect?replicaSet=rs0` | `deploy/start-oliveconnect.ps1` |
| URI backend Docker | `mongodb://mongo1:27017,mongo2:27017,mongo3:27017/oliveconnect?replicaSet=rs0` | `docker-compose.yml` |

Le service one-shot `mongo-init` exécute `rs.initiate()` **une seule fois** puis
attend l'élection du PRIMARY avant de rendre la main ; le backend ne démarre
qu'après (`condition: service_completed_successfully`).

### 7.2 Ce qu'un replica set apporte

- **Haute disponibilité / failover** : si le PRIMARY tombe, un SECONDARY est élu
  automatiquement ; le driver Spring Data se reconnecte seul.
- **Oplog** : les SECONDARY rejouent les écritures du PRIMARY.
- **Transactions multi-documents** : disponibles sur un replica set (pas sur un
  `mongod` standalone).
- **Change streams / retryable writes** : disponibles.

### 7.3 Démo de vérification

Local :

```powershell
powershell -ExecutionPolicy Bypass -File deploy\replica-status.ps1
# set=rs0 primary=true me=127.0.0.1:27017
#   - 127.0.0.1:27017 -> PRIMARY
```

Docker (quand Docker Desktop est lancé) :

```bash
docker compose up -d --build
docker exec oliveconnect-mongo1 mongosh --quiet --eval "rs.status().members.forEach(m => print(m.name + ' -> ' + m.stateStr))"
# mongo1:27017 -> PRIMARY
# mongo2:27017 -> SECONDARY
# mongo3:27017 -> SECONDARY
```

Failover :

```bash
docker stop oliveconnect-mongo1
sleep 10
docker exec oliveconnect-mongo2 mongosh --quiet --eval "rs.status().members.forEach(m => print(m.name + ' -> ' + m.stateStr))"
# mongo2 ou mongo3 est devenu PRIMARY
docker start oliveconnect-mongo1
```

### 7.4 Limites à annoncer honnêtement

- **Local = mono-nœud** : montre le mode replica set, les transactions et les
  change streams, mais **pas de failover** (un seul membre, majorité = 1).
- **Le compose 3 nœuds a été validé syntaxiquement** (`docker compose config --quiet`
  → exit 0) mais **pas exécuté dans cet environnement** : le moteur Docker
  Desktop n'était pas démarré. À lancer une fois Docker ouvert.
- **Pas d'authentification interne** dans le compose (pas de `--keyfile`, pas de
  `MONGO_INITDB_ROOT_USERNAME`) : c'est un montage de démo. En production, ajouter
  un keyfile partagé + des utilisateurs, sinon n'importe qui sur le réseau peut
  rejoindre le set.
- **Pas de transactions dans le code aujourd'hui** : aucun `@Transactional`.
  `TourService.linkHarvests` fait plusieurs `save` successifs. Le replica set rend
  les transactions *possibles* ; il faudrait les activer explicitement.
- **Replica set ≠ sharding** : on réplique les mêmes données pour la
  disponibilité ; on ne partitionne pas les données.

### 7.5 Réponse courte si le jury demande « montre le replica set »

> « Oui. En local c'est un mono-nœud `rs0` : `rs.status()` renvoie PRIMARY, et le
> backend est connecté avec `?replicaSet=rs0`. Le compose Docker monte 3 nœuds
> avec un `mongo-init` qui fait `rs.initiate()` ; on obtient 1 PRIMARY + 2
> SECONDARY, et un `docker stop mongo1` déclenche l'élection d'un nouveau PRIMARY
> en quelques secondes. »

---

## 8. Plan de walkthrough code

| # | Notion | Fichier à ouvrir | Phrase (1–2 lignes) |
| --- | --- | --- | --- |
| 1 | Index | `backend/src/main/java/tn/oliveconnect/config/MongoIndexConfig.java` | « Au démarrage, `ApplicationRunner` garantit les 20 index ; `auto-index-creation` est à `false`, donc c'est la source de vérité. » |
| 2 | Imbrication | `entity/Orchard.java` puis `entity/Plot.java` | « `Orchard` embarque `List<Plot>` et un `GeoJsonPoint` ; `Plot` n'est pas un `@Document`. » |
| 3 | Value object | `entity/GeoJsonPoint.java` | « `{type:'Point', coordinates:[lon,lat]}`, réutilisé par orchard/alert/press, format requis par `2dsphere`. » |
| 4 | Référencement | `entity/Harvest.java` | « `orchardId`, `farmerId`, `tourId` : des IDs simples, indexés, pas des FK. » |
| 5 | Référencement N-N | `entity/Tour.java` + `service/TourService.java` (`linkHarvests`) | « `harvestIds/resourceIds` ; le service charge les récoltes, pose `harvest.tourId`, plafonne à 30 et vérifie le chef d'équipe. » |
| 6 | Index géospatial | `dao/OrchardRepositoryImpl.java` (`findWithinBBox`) | « Polygone bbox + `geometry.intersects(...)` + projection + limite : c'est la requête servie par `geometry_2dsphere`. » |
| 7 | Index composé | `entity/MaturityReading.java` + `dao/MaturityReadingRepository.java` | « `(orchardId, recordedAt desc)` sert directement `findTopByOrchardIdOrderByRecordedAtDesc`. » |
| 8 | TTL | `entity/Notification.java`, `entity/ImportLog.java` | « `expireAfterSeconds` : MongoDB purge les notifications à 90 j et les logs à 180 j. » |
| 9 | Replica set | `docker-compose.yml` + `deploy/start-oliveconnect.ps1` + `deploy/replica-status.ps1` | « Local : mono-nœud `rs0`. Docker : 3 nœuds + `mongo-init`. Le code ne change pas, seule l'URI change. » |
| 10 | Contrôle d'accès | `service/OrchardService.java` (`assertOwner`) | « Le `farmerId` sert aussi à la sécurité : un FARMER ne voit que ses vergers. » |

---

## 9. Questions probables du jury (10) + réponses courtes

1. **Pourquoi MongoDB et pas relationnel ?**
   → Données documentaires naturelles (verger + parcelles + GeoJSON), schéma
   souple, requêtes géospatiales `2dsphere` natives, agrégations.

2. **C'est quoi l'imbrication ici ?**
   → `Orchard.plots` (liste de `Plot`) et `geometry`/`location` (`GeoJsonPoint`)
   stockés dans le document même ; pas de collection `plots`.

3. **Pourquoi ne pas imbriquer les récoltes dans le verger ?**
   → Cardinalité N qui grandit, cycle de vie indépendant, filtres/tris propres
   (statut, date) → référence `orchardId` + index.

4. **Règle embedding vs referencing ?**
   → Imbriquer si « peu, borné, co-accédé, dépendant » ; référencer si
   « beaucoup, partagé, indépendant, interrogé séparément ».

5. **Montre un index et la requête qu'il sert.**
   → `geometry_2dsphere` sur `orchards` sert `findWithinBBox`
   (`geometry.intersects(polygon)`). `farmerId_1_status_1` sert les listes
   farmer + statut.

6. **C'est quoi un index `2dsphere` ?**
   → Index géospatial MongoDB pour points/polygones GeoJSON ; accélère
   `$geoWithin` / `$geoIntersects` (ici la bbox carte).

7. **Pourquoi l'ordre des champs d'un index composé compte ?**
   → Le préfixe doit matcher le filtre puis le tri ; ex.
   `(orchardId, recordedAt desc)` répond à « lectures d'UN verger triées par date ».

8. **C'est quoi un index TTL ?**
   → Index sur un champ date avec `expireAfterSeconds` : MongoDB supprime
   automatiquement les documents expirés (notifs 90 j, logs 180 j).

9. **Vous avez un replica set ?**
   → **Oui.** Local : mono-nœud `rs0` (PRIMARY). Docker : 3 nœuds
   (1 PRIMARY + 2 SECONDARY) avec `rs.initiate()` via `mongo-init`. Le backend
   se connecte avec `?replicaSet=rs0`. Le mono-nœud local ne fait pas de failover ;
   le 3 nœuds Docker oui.

10. **Comment garantissez-vous la cohérence sans FK ?**
    → Contrôles applicatifs (`TourService` vérifie l'existence/état des récoltes,
    le rôle du team leader, max 30 ; suppression d'un verger refusée s'il a des
    récoltes) et opérations séquentielles. Sur un replica set, on pourrait ajouter
    des transactions multi-documents.

---

## 10. Ce qui manque / réponses honnêtes

| Manque | Réponse honnête |
| --- | --- |
| Local mono-nœud | « Pas de failover en local ; le 3 nœuds est dans Docker Compose. » |
| Pas de transactions dans le code | « Disponibles grâce au replica set, mais non utilisées : `TourService` fait plusieurs `save`. À activer avec `@Transactional` si besoin. » |
| `Press.location` sans index `2dsphere` | « Aucune requête géospatiale sur les pressoirs aujourd'hui ; on ajoutera l'index si on fait “pressoir le plus proche”. » |
| Intégrité référentielle non garantie par la BDD | « Choix MongoDB ; compensé par des contrôles service. » |
| Index déclarés en double (annotations + `MongoIndexConfig`) | « `MongoIndexConfig` est la source de vérité au runtime ; les annotations documentent le modèle. » |
| `Tour.harvestIds` + `Harvest.tourId` = double source | « Le service maintient les deux (`linkHarvests` pose `harvest.tourId`) ; à consolider un jour. » |
| Pas de sharding | « Non nécessaire à cette échelle ; les clés candidates sont documentées, mais on ne partitionne pas. » |
| Compose 3 nœuds non exécuté ici | « Validé par `docker compose config` ; à lancer quand Docker Desktop est démarré. » |
| Pas d'auth interne MongoDB dans le compose | « Montage de démo ; en production, keyfile + utilisateurs. » |

---

## 11. Checklist jour de la soutenance (1 page)

- [ ] **Avant** : MongoDB up (27017), `backend/target/oliveconnect.jar` présent,
      frontend buildé (`frontend/dist/frontend/browser/index.html`).
- [ ] **Lancer** : `powershell -ExecutionPolicy Bypass -File deploy\start-oliveconnect.ps1`
      → vérifier http://localhost:8088 (login OK, carte affiche des vergers).
- [ ] **Vérifier le replica set** : `deploy\replica-status.ps1` → `set=rs0`,
      `PRIMARY`.
- [ ] **Comptes démo** : `admin@oliveconnect.tn` / `Admin@123`.
- [ ] **Onglets ouverts dans l'IDE** :
      `MongoIndexConfig.java`, `Orchard.java` + `Plot.java` + `GeoJsonPoint.java`,
      `Harvest.java`, `Tour.java` + `TourService.java`, `OrchardRepositoryImpl.java`,
      `MaturityReading.java` + `MaturityReadingRepository.java`, `Notification.java`,
      `docker-compose.yml`, `deploy/start-oliveconnect.ps1`.
- [ ] **Fil conducteur** : démo → diagramme → schéma → embedding → referencing →
      index → replica set (mono-nœud local, 3 nœuds Docker).
- [ ] **Phrases-clés** :
      « embedding = co-accédé/borné ; referencing = indépendant/N-croissant ;
      compound index = filtre + tri ; 2dsphere = GeoJSON ; TTL = rétention ;
      replica set = HA/failover, 3 nœuds Docker, URI-only à changer. »
- [ ] **Si on demande le replica set** : être franc → local mono-nœud, Docker
      3 nœuds ; montrer `rs.status()` ; parler d'élection, d'oplog, de
      `?replicaSet=rs0`.
- [ ] **Chiffres sûrs** : 11 collections, 20 index métier (+ `_id`), 500 vergers,
      100 récoltes, 1 nœud local / 3 nœuds Docker.
- [ ] **Ne pas inventer** : pas de transactions utilisées, pas d'index geo sur
      `Press.location`, pas d'auth interne Mongo dans le compose, pas de sharding.

---

## Annexe — commandes utiles

```powershell
# État du replica set + données
powershell -ExecutionPolicy Bypass -File deploy\replica-status.ps1

# Index réels de toutes les collections
mongosh --quiet --eval "const d=db.getSiblingDB('oliveconnect'); d.getCollectionNames().sort().forEach(c=>{ print(c); d.getCollection(c).getIndexes().forEach(i=>print('  '+i.name+' '+JSON.stringify(i.key))); });"

# Santé backend / nginx
Invoke-RestMethod http://localhost:8082/actuator/health
Invoke-WebRequest http://localhost:8088/healthz -UseBasicParsing
```
