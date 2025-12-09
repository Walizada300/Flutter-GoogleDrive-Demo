import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_file/open_file.dart';

class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Drive Demo',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: const DriveHomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class DriveHomePage extends StatefulWidget {
  const DriveHomePage({super.key});
  @override
  State<DriveHomePage> createState() => _DriveHomePageState();
}

class _DriveHomePageState extends State<DriveHomePage> {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>[drive.DriveApi.driveScope],
  );

  GoogleSignInAccount? _currentUser;
  drive.DriveApi? _driveApi;
  List<drive.File> _files = [];
  bool _loading = false;

  final String appFolderName = 'FlutterDemoFolder';
  String? appFolderId;

  @override
  void initState() {
    super.initState();
    _googleSignIn.onCurrentUserChanged.listen((account) {
      setState(() => _currentUser = account);
      if (account != null) _initDriveApi();
    });
    _googleSignIn.signInSilently();
  }

  Future<void> _handleSignIn() async {
    try {
      await _googleSignIn.signIn();
    } catch (error) {
      debugPrint('Sign in error: $error');
    }
  }

  Future<void> _handleSignOut() => _googleSignIn.disconnect();

  Future<void> _initDriveApi() async {
    if (_currentUser == null) return;
    final headers = await _currentUser!.authHeaders;
    final client = GoogleAuthClient(headers);
    _driveApi = drive.DriveApi(client);
    await _ensureAppFolderExists();
    await _listFiles();
  }

  Future<void> _ensureAppFolderExists() async {
    if (_driveApi == null) return;
    final q =
        "name = '$appFolderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false";
    final res = await _driveApi!.files.list(
      q: q,
      $fields: "files(id, name)",
      spaces: 'drive',
    );
    if (res.files != null && res.files!.isNotEmpty) {
      appFolderId = res.files!.first.id;
    } else {
      final folder = drive.File();
      folder.name = appFolderName;
      folder.mimeType = 'application/vnd.google-apps.folder';
      final created = await _driveApi!.files.create(folder);
      appFolderId = created.id;
    }
    setState(() {});
  }

  Future<void> _pickAndUploadFile() async {
    if (_driveApi == null || appFolderId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('ابتدا وارد شوید')));
      return;
    }
    final result = await FilePicker.platform.pickFiles(withData: false);
    if (result == null) return;
    final path = result.files.single.path!;
    final fileName = result.files.single.name;
    final file = File(path);

    setState(() => _loading = true);
    try {
      final media = drive.Media(file.openRead(), await file.length());
      final f = drive.File();
      f.name = fileName;
      f.parents = [appFolderId!];
      final created = await _driveApi!.files.create(f, uploadMedia: media);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('آپلود شد: ${created.name}')));
      await _listFiles();
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطا در آپلود: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _listFiles() async {
    if (_driveApi == null || appFolderId == null) return;
    setState(() => _loading = true);
    try {
      final q = "'$appFolderId' in parents and trashed = false";
      final res = await _driveApi!.files.list(
        q: q,
        $fields: "files(id, name, mimeType, size, createdTime)",
        spaces: 'drive',
      );
      setState(() {
        _files = res.files ?? [];
      });
    } catch (e) {
      debugPrint('List error: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _deleteFile(String fileId) async {
    if (_driveApi == null) return;
    try {
      await _driveApi!.files.delete(fileId);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('حذف شد')));
      await _listFiles();
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطا در حذف: $e')));
    }
  }

  Future<void> _openFile(drive.File f) async {
    if (_driveApi == null || f.id == null) return;
    setState(() => _loading = true);
    try {
      final Directory dir = await getTemporaryDirectory();
      final String savePath = '${dir.path}/${f.name}';
      final File file = File(savePath);

      if (!file.existsSync()) {
        final media =
            await _driveApi!.files.get(
                  f.id!,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;

        final sink = file.openWrite();
        await media.stream.pipe(sink);
        await sink.flush();
        await sink.close();
      }

      await OpenFile.open(savePath);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('خطا در باز کردن فایل: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  Widget _buildBody() {
    if (_currentUser == null) {
      return Center(
        child: ElevatedButton(
          onPressed: _handleSignIn,
          child: const Text('Sign in with Google'),
        ),
      );
    }

    return Column(
      children: [
        ListTile(
          leading: GoogleUserCircleAvatar(identity: _currentUser!),
          title: Text(_currentUser!.displayName ?? ''),
          subtitle: Text(_currentUser!.email),
          trailing: IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _handleSignOut,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _pickAndUploadFile,
                icon: const Icon(Icons.upload_file),
                label: const Text('Pick & Upload'),
              ),
              ElevatedButton.icon(
                onPressed: _listFiles,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh list'),
              ),
            ],
          ),
        ),
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child:
              _files.isEmpty
                  ? const Center(child: Text('No files'))
                  : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _files.length,
                    itemBuilder: (context, index) {
                      final f = _files[index];
                      return Card(
                        elevation: 3,
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          title: Text(f.name ?? 'Unnamed'),
                          subtitle: Text(
                            '${f.mimeType ?? ''} • ${f.size ?? ''} bytes',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                onPressed: () => _openFile(f),
                                icon: const Icon(
                                  Icons.open_in_new,
                                  color: Colors.green,
                                ),
                                tooltip: 'Open File',
                              ),
                              IconButton(
                                onPressed: () => _deleteFile(f.id!),
                                icon: const Icon(
                                  Icons.delete,
                                  color: Colors.red,
                                ),
                                tooltip: 'Delete File',
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Google Drive Demo')),
      body: _buildBody(),
    );
  }
}
