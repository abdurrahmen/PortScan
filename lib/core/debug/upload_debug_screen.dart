import 'dart:io';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/local_database.dart';
import '../services/upload_queue_worker.dart';

class UploadDebugScreen extends ConsumerStatefulWidget {
  const UploadDebugScreen({super.key});

  @override
  ConsumerState<UploadDebugScreen> createState() => _State();
}

class _State extends ConsumerState<UploadDebugScreen> {
  final _log = <String>[];
  final _scrollController = ScrollController();
  final _reserveIdController = TextEditingController();

  void _p(String msg) {
    // ignore: avoid_print
    print('[UPLOAD_DEBUG] $msg');
    if (mounted) {
      setState(() => _log.add(msg));
      Future.delayed(const Duration(milliseconds: 50), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  // Test 1: local file write
  Future<void> _testLocalWrite() async {
    _p('=== TEST 1: LOCAL FILE WRITE ===');
    try {
      final tempDir = await getTemporaryDirectory();
      final path = '${tempDir.path}/test_upload_${DateTime.now().millisecondsSinceEpoch}.txt';
      final file = File(path);
      await file.writeAsString('Test upload payload content');

      final exists = await file.exists();
      final size = await file.length();
      _p('Local temp file created at: $path');
      _p('File exists verification: $exists');
      _p('File size: $size bytes');

      // Cleanup local test text file
      await file.delete();
      _p('Test 1 passed successfully.');
    } catch (e) {
      _p('Test 1 FAILED: $e');
    }
  }

  // Test 2: queue insertion
  Future<void> _testQueueInsert() async {
    _p('=== TEST 2: QUEUE INSERTION ===');
    try {
      final db = ref.read(localDatabaseProvider);
      final id = 'test_entry_${DateTime.now().millisecondsSinceEpoch}';
      
      _p('Inserting mock row into drift table pending_photo_uploads...');
      await db.into(db.pendingPhotoUploads).insert(
        PendingPhotoUploadsCompanion.insert(
          id: id,
          reserveEntryId: 'KNOWN_TEST_ID',
          localFilePath: '/mock/path/photo.jpg',
          photoIndex: 0,
          status: const Value('pending'),
        ),
      );

      _p('Mock row inserted. Querying pending table...');
      final rows = await db.select(db.pendingPhotoUploads).get();
      _p('Found ${rows.length} rows in pending_photo_uploads:');
      for (final r in rows) {
        _p(' - ID: ${r.id}, ReserveID: ${r.reserveEntryId}, Path: ${r.localFilePath}, Status: ${r.status}');
      }

      // Cleanup mock row
      _p('Cleaning up mocked test row...');
      await (db.delete(db.pendingPhotoUploads)..where((t) => t.id.equals(id))).go();
      _p('Test 2 passed.');
    } catch (e) {
      _p('Test 2 FAILED: $e');
    }
  }

  // Test 3: manual drain trigger with full step logging
  Future<void> _testManualDrain() async {
    _p('=== TEST 3: MANUAL DRAIN ===');
    try {
      _p('Obtaining UploadQueueWorker instance...');
      final worker = ref.read(uploadQueueWorkerProvider);
      
      _p('Triggering queue process / drain...');
      await worker.processQueue();
      _p('Worker processQueue invocation successfully finished.');
      _p('Check debug console log for internal steps if any items were pending.');
    } catch (e) {
      _p('Test 3 FAILED: $e');
    }
  }

  // Test 4: direct SQL function test
  Future<void> _testSqlFunctionDirectly() async {
    _p('=== TEST 4: DIRECT SQL FUNCTION TEST ===');
    try {
      final client = Supabase.instance.client;
      // We will search for a known reserve inspection ID or create a dummy metadata if possible.
      // But typically we should use a known ID from a rapid capture.
      final reserveId = _reserveIdController.text.trim();
      if (reserveId.isEmpty) {
        _p('Please provide a KNOWN_TEST_ID in the text field above first.');
        return;
      }

      _p('Calling RPC append_reserve_photo for reserve ID: $reserveId...');
      await client.rpc('append_reserve_photo', params: {
        'p_reserve_id': reserveId,
        'p_photo_index': 0,
        'p_url': 'https://example.com/test_diagnostic.jpg',
      });
      _p('RPC call succeeded.');

      final row = await client
          .from('reserve_inspections')
          .select('photos')
          .eq('id', reserveId)
          .single();
      _p('Resulting photos array: ${row['photos']}');
      _p('Test 4 completed.');
    } catch (e) {
      _p('RPC FAILED: $e');
      _p('If this says "function does not exist" — the SQL migration was');
      _p('written page/file but never executed. Use Supabase SQL Editor.');
    }
  }

  // Test 5: full real pipeline state lookup
  Future<void> _testFullPipeline() async {
    _p('=== TEST 5: FULL PIPELINE STATUS ===');
    try {
      final db = ref.read(localDatabaseProvider);
      final reserveId = _reserveIdController.text.trim();
      
      _p('Querying drift database rows...');
      final localRows = await db.select(db.pendingPhotoUploads).get();
      _p('Total local queue items: ${localRows.length}');
      
      if (reserveId.isNotEmpty) {
        final filtered = localRows.where((r) => r.reserveEntryId == reserveId).toList();
        _p('Local items for Reserve ID "$reserveId": ${filtered.length}');
        for (final r in filtered) {
          _p(' - ID: ${r.id}, Index: ${r.photoIndex}, Status: ${r.status}');
        }

        _p('Querying Supabase reserve_inspections for $reserveId...');
        final client = Supabase.instance.client;
        final row = await client
            .from('reserve_inspections')
            .select('photos, vin, model, state')
            .eq('id', reserveId)
            .maybeSingle();

        if (row != null) {
          _p('Remote Status: Model=${row['model']}, VIN=${row['vin']}, State=${row['state']}');
          _p('Remote Photos Array: ${row['photos']}');
        } else {
          _p('No reserve_inspections row found for Reserve ID: $reserveId');
        }
      } else {
        _p('Enter a Reserve ID to inspect specific details.');
      }
    } catch (e) {
      _p('Test 5 Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Diagnostic Upload Queue'),
        backgroundColor: const Color(0xFF1E1E2E),
      ),
      body: Container(
        color: const Color(0xFF181825),
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _reserveIdController,
              decoration: const InputDecoration(
                labelText: 'Reserve Entry ID (UUID or mock)',
                labelStyle: TextStyle(color: Colors.white70),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white30)),
              ),
              style: const TextStyle(color: Colors.white),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton(
                  onPressed: _testLocalWrite,
                  child: const Text('T1: Check Local Write'),
                ),
                ElevatedButton(
                  onPressed: _testQueueInsert,
                  child: const Text('T2: Check Drift Queue'),
                ),
                ElevatedButton(
                  onPressed: _testManualDrain,
                  child: const Text('T3: Trigger Drain'),
                ),
                ElevatedButton(
                  onPressed: _testSqlFunctionDirectly,
                  child: const Text('T4: Call RPC'),
                ),
                ElevatedButton(
                  onPressed: _testFullPipeline,
                  child: const Text('T5: Get Status'),
                ),
                ElevatedButton(
                  onPressed: () => setState(() => _log.clear()),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red[800]),
                  child: const Text('Clear Log'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF11111B),
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(8),
                child: ListView.builder(
                  controller: _scrollController,
                  itemCount: _log.length,
                  itemBuilder: (context, index) {
                    return Text(
                      _log[index],
                      style: const TextStyle(
                        color: Colors.lightGreenAccent,
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
