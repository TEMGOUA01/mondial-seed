// lib/screens/formations_screen.dart
import 'package:flutter/material.dart';
import '../services/language_service.dart';
import '../models/formationt.dart';
import '../services/formation_service.dart';

class FormationsScreen extends StatelessWidget {
  const FormationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final List<Formation> formations = FormationService.getFormations();
    final screenSize = MediaQuery.of(context).size;
    final isTablet = screenSize.width > 600;

    return Scaffold(
      appBar: AppBar(
        title: Text(LanguageService().getText('nos_formations')),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: EdgeInsets.only(
            left: isTablet ? 24.0 : 16.0,
            right: isTablet ? 24.0 : 16.0,
            top: 16.0,
            bottom: 16.0,
          ),
          itemCount: formations.length,
          itemBuilder: (context, index) {
            final formation = formations[index];
            return _buildFormationCard(formation, isTablet);
          },
        ),
      ),
    );
  }

  Widget _buildFormationCard(Formation formation, bool isTablet) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardHeight = isTablet ? 160.0 : 140.0;
        final imageSize = isTablet ? 120.0 : 90.0;

        return Container(
          height: cardHeight,
          margin: const EdgeInsets.symmetric(vertical: 8.0),
          child: Card(
            elevation: 4.0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.0),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image avec gestion d'erreur et loading
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8.0),
                    child: SizedBox(
                      width: imageSize,
                      height: imageSize,
                      child: Image.network(
                        formation.imageUrl,
                        width: imageSize,
                        height: imageSize,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            width: imageSize,
                            height: imageSize,
                            color: Colors.grey[200],
                            child: Center(
                              child: CircularProgressIndicator(
                                value:
                                    loadingProgress.expectedTotalBytes != null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                          loadingProgress.expectedTotalBytes!
                                    : null,
                              ),
                            ),
                          );
                        },
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            width: imageSize,
                            height: imageSize,
                            color: Colors.grey[300],
                            child: const Icon(
                              Icons.broken_image,
                              color: Colors.grey,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 16.0),

                  // Contenu textuel avec gestion de débordement
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: Text(
                            formation.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 4.0),
                        Flexible(
                          child: Text(
                            formation.description,
                            style: const TextStyle(color: Colors.grey),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '\$${formation.price.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.amber,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}