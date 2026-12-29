// lib/services/product_service.dart
//
// Talks to the confirmed `products` table, plus `flash_sales` for the
// optional flash sale created from the Add Product screen. Ownership
// flows through store_id -> stores.owner_id at the RLS layer — this
// service never accepts or trusts a client-passed user id.
//
// products.condition / colors / specs come from sql/004_product_details.sql.
//
// Image uploads go to the `product-images` storage bucket.
//
// flash_sales columns (confirmed against the live schema): id, created_at,
// store_id (NOT NULL), product_id (NOT NULL), discount_pct (NOT NULL),
// sale_price (NOT NULL), starts_at (NOT NULL), ends_at (NOT NULL),
// stock_limit, sold_count (default 0), is_active (default true).
// RLS: "Store owners can manage flash sales" (ALL) + public SELECT.

import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/product_model.dart';
import 'store_service.dart';

class ProductService {
  ProductService._();
  static final ProductService instance = ProductService._();

  final SupabaseClient _client = Supabase.instance.client;

  Future<List<ProductModel>> fetchProductsByStore(String storeId) async {
    final rows = await _client
        .from('products')
        .select()
        .eq('store_id', storeId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((r) => ProductModel.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<ProductModel> fetchProductById(String productId) async {
    final row =
        await _client.from('products').select().eq('id', productId).single();
    return ProductModel.fromMap(row);
  }

  /// Simple count via row length rather than a `.count()` call — keeps
  /// this working regardless of supabase_flutter version, and 15 free
  /// slots is not a scale where this matters.
  Future<int> fetchProductCount(String storeId) async {
    final rows =
        await _client.from('products').select('id').eq('store_id', storeId);
    return (rows as List).length;
  }

  Future<ProductModel> createProduct({
    required String storeId,
    required String title,
    String? description,
    required double price,
    double? comparePrice,
    String? categoryId,
    int stock = 0,
    List<String> images = const [],
    List<String> tags = const [],
    String? condition,
    List<String> colors = const [],
    List<ProductSpec> specs = const [],
  }) async {
    final row = await _client
        .from('products')
        .insert({
          'store_id': storeId,
          'title': title.trim(),
          'description': (description == null || description.trim().isEmpty)
              ? null
              : description.trim(),
          'price': price,
          'compare_price': comparePrice,
          'category_id': categoryId,
          'stock': stock,
          'images': images,
          'tags': tags,
          'condition': condition,
          'colors': colors,
          'specs': specs.map((e) => e.toMap()).toList(),
        })
        .select()
        .single();
    return ProductModel.fromMap(row);
  }

  /// Creates an active flash sale for an existing product. Throws on
  /// failure — the caller decides how to tell the seller, because the
  /// product itself is already saved by the time this runs.
  Future<void> createFlashSale({
    required String storeId,
    required String productId,
    required int discountPct,
    required double salePrice,
    required DateTime endsAt,
    int? stockLimit,
  }) async {
    await _client.from('flash_sales').insert({
      'store_id': storeId,
      'product_id': productId,
      'discount_pct': discountPct,
      'sale_price': salePrice,
      'starts_at': DateTime.now().toUtc().toIso8601String(),
      'ends_at': endsAt.toUtc().toIso8601String(),
      'stock_limit': stockLimit,
      'is_active': true,
    });
  }

  /// Deletes the row first, then its photos, so a refused delete never
  /// leaves a live product with broken pictures.
  Future<void> deleteProduct(String productId) async {
    final rows = await _client
        .from('products')
        .delete()
        .eq('id', productId)
        .select('images');
    for (final row in rows) {
      for (final url in (row['images'] as List?) ?? const []) {
        await StoreService.instance
            .deleteImage(bucket: 'product-images', publicUrl: url as String);
      }
    }
  }

  Future<void> setActive(String productId, bool isActive) async {
    await _client
        .from('products')
        .update({'is_active': isActive}).eq('id', productId);
  }

  /// Uploads one product image and returns its public URL. Scoped by
  /// store_id (not product_id) so images can upload before the product
  /// row exists — same pattern as store cover/logo uploads.
  Future<String> uploadProductImage({
    required String storeId,
    required File file,
    int index = 0,
  }) async {
    final ext = file.path.split('.').last;
    final path =
        '$storeId/${DateTime.now().millisecondsSinceEpoch}_$index.$ext';
    final bytes = await file.readAsBytes();
    await _client.storage.from('product-images').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
    return _client.storage.from('product-images').getPublicUrl(path);
  }

  /// Assumes `categories` has `id` + `name` columns — near-certain but
  /// unconfirmed against the live schema. If this throws a column
  /// error, send the categories table schema and it's a one-line fix.
  Future<List<Map<String, dynamic>>> fetchCategories() async {
    final rows =
        await _client.from('categories').select('id, name').order('name');
    return (rows as List).cast<Map<String, dynamic>>();
  }
}