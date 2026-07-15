import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _tabletUrlKey = 'tablet_url';
const _tabletHostKey = 'tablet_host';
const _kioskChannel = MethodChannel('restaurant_tablet/kiosk');

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await WakelockPlus.enable();
  runApp(const RestaurantTabletApp());
}

class RestaurantTabletApp extends StatelessWidget {
  const RestaurantTabletApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Restaurant Tablet',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE85D04)),
        useMaterial3: true,
      ),
      home: const TabletHome(),
    );
  }
}

class TabletHome extends StatefulWidget {
  const TabletHome({super.key});

  @override
  State<TabletHome> createState() => _TabletHomeState();
}

class _TabletHomeState extends State<TabletHome> with WidgetsBindingObserver {
  WebViewController? _webViewController;
  String? _tabletUrl;
  String? _allowedHost;
  bool _loading = true;
  bool _scannerOpen = false;
  bool _scanLocked = false;
  bool _webLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      WakelockPlus.enable();
      _enterKioskMode();
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  Future<void> _boot() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_tabletUrlKey);
    final savedHost = prefs.getString(_tabletHostKey);

    setState(() {
      _tabletUrl = savedUrl;
      _allowedHost = savedHost;
      _scannerOpen = savedUrl == null;
      _loading = false;
    });

    if (savedUrl != null) {
      _openWebView(savedUrl);
    }

    _enterKioskMode();
  }

  Future<void> _enterKioskMode() async {
    try {
      await _kioskChannel.invokeMethod('enterKioskMode');
    } catch (_) {
      // Android only. If lock task is not available, the app still runs fullscreen.
    }
  }

  Future<void> _clearConfiguration() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tabletUrlKey);
    await prefs.remove(_tabletHostKey);
    setState(() {
      _tabletUrl = null;
      _allowedHost = null;
      _webViewController = null;
      _scannerOpen = true;
      _scanLocked = false;
    });
  }

  void _openWebView(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      setState(() => _scannerOpen = true);
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFAF7F2))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _webLoading = true),
          onPageFinished: (_) => setState(() => _webLoading = false),
          onNavigationRequest: (request) {
            return _canNavigate(request.url)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onUrlChange: (change) {
            final current = change.url;
            if (current != null) {
              _rememberTabletUrlIfReady(current);
            }
          },
        ),
      )
      ..loadRequest(uri);

    setState(() {
      _webViewController = controller;
      _scannerOpen = false;
    });
  }

  bool _canNavigate(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }

    if (_allowedHost == null || uri.host == _allowedHost) {
      return true;
    }

    final host = uri.host.toLowerCase();
    return host.endsWith('mercadopago.com') ||
        host.endsWith('mercadopago.com.uy') ||
        host.endsWith('mercadolibre.com');
  }

  Future<void> _rememberTabletUrlIfReady(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.length != 2) {
      return;
    }

    if (uri.pathSegments.first != 'tablet') {
      return;
    }

    final token = uri.pathSegments.last;
    if (token == 'launch' || token == 'setup') {
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tabletUrlKey, url);
    await prefs.setString(_tabletHostKey, uri.host);

    if (mounted) {
      setState(() {
        _tabletUrl = url;
        _allowedHost = uri.host;
      });
    }
  }

  void _handleQrCapture(BarcodeCapture capture) {
    if (_scanLocked) {
      return;
    }

    final value = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .firstOrNull;

    if (value == null) {
      return;
    }

    final uri = Uri.tryParse(value);
    final isSetupQr =
        uri != null &&
        uri.pathSegments.length >= 3 &&
        uri.pathSegments[0] == 'tablet' &&
        uri.pathSegments[1] == 'setup';

    if (!isSetupQr) {
      _showMessage('Escanea el QR generado desde Mesas y tablets.');
      return;
    }

    setState(() {
      _scanLocked = true;
      _allowedHost = uri.host;
    });
    _openWebView(value);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFFFAF7F2),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Stack(
                  children: [
                    if (_scannerOpen || _webViewController == null)
                      ScannerView(onDetect: _handleQrCapture)
                    else
                      WebViewWidget(controller: _webViewController!),
                    if (_webLoading)
                      const LinearProgressIndicator(minHeight: 4),
                    Positioned(
                      right: 12,
                      top: 12,
                      child: AdminTools(
                        hasConfiguration: _tabletUrl != null,
                        onReload: () => _webViewController?.reload(),
                        onScan: () => setState(() {
                          _scannerOpen = true;
                          _scanLocked = false;
                        }),
                        onClear: _clearConfiguration,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class ScannerView extends StatelessWidget {
  const ScannerView({super.key, required this.onDetect});

  final void Function(BarcodeCapture capture) onDetect;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(onDetect: onDetect),
        Container(color: Colors.black.withValues(alpha: 0.22)),
        Center(
          child: Container(
            width: 340,
            height: 340,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 4),
              borderRadius: BorderRadius.circular(28),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.qr_code_scanner, size: 42, color: Color(0xFFE85D04)),
                SizedBox(height: 8),
                Text(
                  'Escanea el QR de configuracion',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                ),
                SizedBox(height: 4),
                Text(
                  'Admin > Mesas y tablets > QR o Configurar tablet',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class AdminTools extends StatelessWidget {
  const AdminTools({
    super.key,
    required this.hasConfiguration,
    required this.onReload,
    required this.onScan,
    required this.onClear,
  });

  final bool hasConfiguration;
  final VoidCallback onReload;
  final VoidCallback onScan;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Herramientas',
      icon: const Icon(Icons.more_vert, color: Colors.white),
      color: Colors.white,
      onSelected: (value) {
        switch (value) {
          case 'reload':
            onReload();
            break;
          case 'scan':
            onScan();
            break;
          case 'clear':
            onClear();
            break;
        }
      },
      itemBuilder: (context) => [
        if (hasConfiguration)
          const PopupMenuItem(value: 'reload', child: Text('Recargar mesa')),
        const PopupMenuItem(value: 'scan', child: Text('Escanear QR')),
        if (hasConfiguration)
          const PopupMenuItem(
            value: 'clear',
            child: Text('Borrar configuracion'),
          ),
      ],
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
