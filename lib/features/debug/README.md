# Debug Access System

## Vue d'ensemble

Le système d'accès debug permet d'accéder à l'écran `DebugHiveScreen` de manière sécurisée et discrète, uniquement en mode debug (`kDebugMode`).

## Fonctionnalités

### 🖥️ Desktop & Web - Raccourci Clavier
- **Raccourci** : `Ctrl + Shift + D`
- **Activation** : Appuyer simultanément sur Ctrl, Shift et D
- **Disponibilité** : Desktop (Windows, macOS, Linux) et Web

### 📱 Mobile - Geste Secret
- **Geste** : 5 taps rapides sur le titre principal du dashboard
- **Délai** : Moins de 3 secondes entre les taps
- **Feedback** : SnackBar "🐛 Debug Hive activé"
- **Disponibilité** : Mobile (Android, iOS)

## Architecture

### DebugAccessHelper (`services/debug_access_helper.dart`)
Service singleton qui gère :
- Les raccourcis clavier globaux
- Les gestes secrets
- La navigation sécurisée vers `DebugHiveScreen`

### Intégration
Le service est intégré dans les dashboards principaux :
- `DesktopDashboard` : raccourcis clavier + geste sur le titre
- `MobileDashboard` : raccourcis clavier + geste sur le titre

## Utilisation

### Pour les développeurs
1. **Activer le mode debug** dans votre IDE (Run > Debug)
2. **Desktop/Web** : Appuyer sur `Ctrl + Shift + D`
3. **Mobile** : Taper 5 fois rapidement sur le titre du dashboard
4. L'écran DebugHiveScreen s'ouvre automatiquement

### Sécurité
- **Mode debug uniquement** : `assert(kDebugMode)` partout
- **Invisible en production** : aucune UI visible
- **Navigation sécurisée** : utilise le Navigator existant
- **Aucune route exposée** : pas d'accès direct en release

## DebugHiveScreen

Une fois accessible, l'écran permet de :
- 📊 Visualiser toutes les boxes Hive ouvertes
- 🔍 Explorer les données au format JSON
- 🗑️ Vider les boxes (avec confirmation)
- 🔄 Mise à jour temps réel des changements

## Exemple d'utilisation

```dart
// Dans un widget
final debugHelper = DebugAccessHelper.instance;

// Envelopper un widget avec geste secret
child: debugHelper.wrapWithSecretGesture(
  context: context,
  snackBarMessage: 'Debug activé',
  child: Text('Titre principal'),
),

// Configurer les raccourcis clavier
@override
void initState() {
  super.initState();
  debugHelper.setupKeyboardShortcuts(context);
}

@override
void dispose() {
  debugHelper.disposeKeyboardShortcuts();
  super.dispose();
}
```

## Notes techniques

- Le système utilise `ServicesBinding.instance.keyboard` pour les raccourcis
- Les gestes sont détectés avec un `GestureDetector` personnalisé
- La sécurité est assurée par des assertions `kDebugMode`
- Compatible avec tous les navigateurs modernes pour le Web
