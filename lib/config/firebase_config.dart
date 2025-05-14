import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../services/firebase_messaging_service.dart';

class FirebaseConfig {
  Future<void> initializeFirebase([BuildContext? context]) async {
    try {
      await Firebase.initializeApp();

      // Initialize Firebase Messaging Service
      final messagingService = FirebaseMessagingService();
      await messagingService.initialize();
    } catch (e) {
      debugPrint('Error initializing Firebase: $e');
    }
  }
}
