import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../../features/sales/models/cart_item.dart';
import '../../features/inventory/models/product.dart';

/// Service pour gérer l'impression des documents (factures, inventaire)
class PrintService {
  // Le service ne nécessite plus de SessionService pour l'instant
  PrintService();

  /// Imprime une facture POS
  Future<void> printInvoice({
    required String invoiceId,
    required List<CartItem> items,
    required double total,
    required double paidAmount,
    required double changeAmount,
    required String customerName,
    required DateTime date,
  }) async {
    try {
      final pdf = await _generateInvoicePdf(
        invoiceId: invoiceId,
        items: items,
        total: total,
        paidAmount: paidAmount,
        changeAmount: changeAmount,
        customerName: customerName,
        date: date,
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf,
        name: 'Facture_$invoiceId',
      );
    } catch (e) {
      debugPrint('❌ Erreur impression facture: $e');
      rethrow;
    }
  }

  /// Imprime l'inventaire complet
  Future<void> printInventory({
    required List<Product> products,
    required String storeName,
  }) async {
    try {
      final pdf = await _generateInventoryPdf(products: products, storeName: storeName);

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf,
        name: 'Inventaire_${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
      );
    } catch (e) {
      debugPrint('❌ Erreur impression inventaire: $e');
      rethrow;
    }
  }

  /// Génère le PDF de la facture
  Future<Uint8List> _generateInvoicePdf({
    required String invoiceId,
    required List<CartItem> items,
    required double total,
    required double paidAmount,
    required double changeAmount,
    required String customerName,
    required DateTime date,
  }) async {
    final pdf = pw.Document();

    // Polices
    final regularFont = await PdfGoogleFonts.robotoRegular();
    final boldFont = await PdfGoogleFonts.robotoBold();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // En-tête
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: PdfColors.blue,
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'FACTURE',
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: 24,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    pw.Text(
                      'Magasin',
                      style: pw.TextStyle(
                        font: regularFont,
                        fontSize: 16,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 20),

              // Informations facture
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'N° Facture: $invoiceId',
                        style: pw.TextStyle(font: boldFont, fontSize: 12),
                      ),
                      pw.Text(
                        'Date: ${DateFormat('dd/MM/yyyy HH:mm').format(date)}',
                        style: pw.TextStyle(font: regularFont, fontSize: 12),
                      ),
                      pw.Text(
                        'Client: $customerName',
                        style: pw.TextStyle(font: regularFont, fontSize: 12),
                      ),
                    ],
                  ),
                  // QR Code avec ID de la facture
                  pw.Container(
                    width: 60,
                    height: 60,
                    child: pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: invoiceId,
                      width: 60,
                      height: 60,
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 20),

              // Tableau des articles
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey),
                children: [
                  // En-tête du tableau
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: PdfColors.grey200),
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Article',
                          style: pw.TextStyle(font: boldFont, fontSize: 10),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Qté',
                          style: pw.TextStyle(font: boldFont, fontSize: 10),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Prix Unit.',
                          style: pw.TextStyle(font: boldFont, fontSize: 10),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(8),
                        child: pw.Text(
                          'Total',
                          style: pw.TextStyle(font: boldFont, fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                  // Lignes des articles
                  ...items.map((item) => pw.TableRow(
                    children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(
                          item.product.name,
                          style: pw.TextStyle(font: regularFont, fontSize: 9),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(
                          '${item.quantity}',
                          style: pw.TextStyle(font: regularFont, fontSize: 9),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(
                          '${item.product.price.toStringAsFixed(0)} CFA',
                          style: pw.TextStyle(font: regularFont, fontSize: 9),
                        ),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(
                          '${(item.product.price * item.quantity).toStringAsFixed(0)} CFA',
                          style: pw.TextStyle(font: regularFont, fontSize: 9),
                        ),
                      ),
                    ],
                  )),
                ],
              ),

              pw.SizedBox(height: 20),

              // Totaux
              pw.Container(
                alignment: pw.Alignment.centerRight,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Text(
                            'Total: ${total.toStringAsFixed(0)} CFA',
                            style: pw.TextStyle(
                              font: boldFont,
                              fontSize: 14,
                              color: PdfColors.black,
                            ),
                          ),
                          pw.SizedBox(height: 5),
                          pw.Text(
                            'Payé: ${paidAmount.toStringAsFixed(0)} CFA',
                            style: pw.TextStyle(font: regularFont, fontSize: 12),
                          ),
                          pw.Text(
                            'Monnaie: ${changeAmount.toStringAsFixed(0)} CFA',
                            style: pw.TextStyle(font: regularFont, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              pw.SizedBox(height: 30),

              // Pied de page
              pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Column(
                  children: [
                    pw.Text(
                      'Merci pour votre achat !',
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: 12,
                        color: PdfColors.black,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                    pw.SizedBox(height: 5),
                    pw.Text(
                      'Imprimé le ${DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now())}',
                      style: pw.TextStyle(
                        font: regularFont,
                        fontSize: 8,
                        color: PdfColors.grey600,
                      ),
                      textAlign: pw.TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  /// Génère le PDF de l'inventaire
  Future<Uint8List> _generateInventoryPdf({
    required List<Product> products,
    required String storeName,
  }) async {
    final pdf = pw.Document();

    // Polices
    final regularFont = await PdfGoogleFonts.robotoRegular();
    final boldFont = await PdfGoogleFonts.robotoBold();

    // Grouper les produits par catégorie
    final groupedProducts = <String, List<Product>>{};
    for (final product in products) {
      final category = product.category;
      groupedProducts.putIfAbsent(category, () => []).add(product);
    }

    // Trier les catégories
    final sortedCategories = groupedProducts.keys.toList()..sort();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return [
            // En-tête
            pw.Container(
              padding: const pw.EdgeInsets.all(20),
              decoration: pw.BoxDecoration(
                color: PdfColors.green,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(
                    'ÉTAT DES STOCKS',
                    style: pw.TextStyle(
                      font: boldFont,
                      fontSize: 20,
                      color: PdfColors.white,
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Text(
                    storeName,
                    style: pw.TextStyle(
                      font: regularFont,
                      fontSize: 14,
                      color: PdfColors.white,
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    'Au ${DateFormat('dd/MM/yyyy à HH:mm').format(DateTime.now())}',
                    style: pw.TextStyle(
                      font: regularFont,
                      fontSize: 12,
                      color: PdfColors.white,
                    ),
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 20),

            // Statistiques générales
            pw.Container(
              padding: const pw.EdgeInsets.all(15),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  pw.Column(
                    children: [
                      pw.Text(
                        '${products.length}',
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 18,
                          color: PdfColors.blue,
                        ),
                      ),
                      pw.Text(
                        'Produits',
                        style: pw.TextStyle(font: regularFont, fontSize: 10),
                      ),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Text(
                        '${products.where((p) => p.quantity > 0).length}',
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 18,
                          color: PdfColors.green,
                        ),
                      ),
                      pw.Text(
                        'En stock',
                        style: pw.TextStyle(font: regularFont, fontSize: 10),
                      ),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Text(
                        '${products.where((p) => p.quantity == 0).length}',
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 18,
                          color: PdfColors.red,
                        ),
                      ),
                      pw.Text(
                        'Rupture',
                        style: pw.TextStyle(font: regularFont, fontSize: 10),
                      ),
                    ],
                  ),
                  pw.Column(
                    children: [
                      pw.Text(
                        '${products.where((p) => p.quantity <= 5).length}', // Seuil critique à 5
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 18,
                          color: PdfColors.orange,
                        ),
                      ),
                      pw.Text(
                        'Critique',
                        style: pw.TextStyle(font: regularFont, fontSize: 10),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            pw.SizedBox(height: 20),

            // Produits par catégorie
            ...sortedCategories.map((category) {
              final categoryProducts = groupedProducts[category]!;
              // Trier par nom
              categoryProducts.sort((a, b) => a.name.compareTo(b.name));

              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // En-tête de catégorie
                  pw.Container(
                    padding: const pw.EdgeInsets.all(8),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.blue50,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      '$category (${categoryProducts.length} produits)',
                      style: pw.TextStyle(
                        font: boldFont,
                        fontSize: 12,
                        color: PdfColors.blue900,
                      ),
                    ),
                  ),

                  pw.SizedBox(height: 10),

                  // Tableau des produits
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.grey300),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(3), // Nom
                      1: const pw.FlexColumnWidth(1), // Stock
                      2: const pw.FlexColumnWidth(1), // Prix achat
                      3: const pw.FlexColumnWidth(1), // Prix vente
                      4: const pw.FlexColumnWidth(1), // Valeur
                    },
                    children: [
                      // En-tête du tableau
                      pw.TableRow(
                        decoration: pw.BoxDecoration(color: PdfColors.grey200),
                        children: [
                          pw.Container(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              'Produit',
                              style: pw.TextStyle(font: boldFont, fontSize: 9),
                            ),
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              'Stock',
                              style: pw.TextStyle(font: boldFont, fontSize: 9),
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              'Prix A.',
                              style: pw.TextStyle(font: boldFont, fontSize: 9),
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              'Prix V.',
                              style: pw.TextStyle(font: boldFont, fontSize: 9),
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                          pw.Container(
                            padding: const pw.EdgeInsets.all(6),
                            child: pw.Text(
                              'Valeur',
                              style: pw.TextStyle(font: boldFont, fontSize: 9),
                              textAlign: pw.TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                      // Lignes des produits
                      ...categoryProducts.map((product) => pw.TableRow(
                        children: [
                        pw.Container(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            product.name,
                            style: pw.TextStyle(
                              font: regularFont,
                              fontSize: 8,
                              color: product.quantity == 0 ? PdfColors.red : PdfColors.black,
                            ),
                          ),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            '${product.quantity}',
                            style: pw.TextStyle(
                              font: regularFont,
                              fontSize: 8,
                              color: product.quantity == 0
                                  ? PdfColors.red
                                  : (product.quantity <= 5
                                      ? PdfColors.orange
                                      : PdfColors.black), // Seuil critique à 5
                            ),
                            textAlign: pw.TextAlign.center,
                          ),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            'N/A', // Pas de prix d'achat dans le modèle
                            style: pw.TextStyle(font: regularFont, fontSize: 8),
                            textAlign: pw.TextAlign.center,
                          ),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            product.price.toStringAsFixed(0),
                            style: pw.TextStyle(font: regularFont, fontSize: 8),
                            textAlign: pw.TextAlign.center,
                          ),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            (product.price * product.quantity).toStringAsFixed(0),
                            style: pw.TextStyle(
                              font: regularFont,
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                            ),
                            textAlign: pw.TextAlign.center,
                          ),
                        ),
                        ],
                      )),
                    ],
                  ),

                  pw.SizedBox(height: 15),
                ],
              );
            }),
          ];
        },
      ),
    );

    return pdf.save();
  }
}
