import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import '../models/route.dart' as app_route;
import '../services/route_service.dart';
import '../services/product_service.dart';
import '../services/auth_service.dart';
import '../services/printer_service.dart';
import '../screens/printer_screen.dart';
import '../models/product.dart';
import '../utils/colors.dart';
import '../widgets/custom_button.dart';

class ClientVisitScreen extends StatefulWidget {
  final app_route.RouteClient client;

  const ClientVisitScreen({super.key, required this.client});

  @override
  State<ClientVisitScreen> createState() => _ClientVisitScreenState();
}

class _ClientVisitScreenState extends State<ClientVisitScreen> {
  late app_route.RouteClient _client;
  Map<String, int> _productQuantities = {};
  bool _loadingProducts = true;
  List<Product> _products = [];
  String _paymentMethod = 'Efectivo';
  double _amountPaid = 0.0;
  final TextEditingController _amountPaidController = TextEditingController();
  final TextEditingController _cancelReasonController = TextEditingController();
  File? _photoEvidence;
  bool _hasSaleOrClosed = false;

  Future<void> _openMapsRoute() async {
    // Construir query destino con la dirección del cliente
    final destination = Uri.encodeComponent(_client.address);
    // Intentar abrir Google Maps con rutas desde ubicación actual
    final googleMapsUrl = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$destination&travelmode=driving');
    if (await canLaunchUrl(googleMapsUrl)) {
      await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
    } else {
      // Fallback a URL genérica
      await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void initState() {
    super.initState();
    _client = widget.client;
    _hasSaleOrClosed = _client.sales.isNotEmpty ||
        _client.status == app_route.VisitStatus.closed;
    _initProducts();
  }

  Future<void> _initProducts() async {
    final items = await ProductService.getAllProducts();
    await ProductService.fetchLotesDisponibles();
    setState(() {
      _products = items;
      for (var product in _products) {
        _productQuantities[product.id] = 0;
      }
      _loadingProducts = false;
    });
  }

  @override
  void dispose() {
    _amountPaidController.dispose();
    _cancelReasonController.dispose();
    super.dispose();
  }

  double get _totalAmount {
    double total = 0;
    for (var entry in _productQuantities.entries) {
      final product = ProductService.getProductById(entry.key);
      if (product != null) {
        total += product.price * entry.value;
      }
    }
    return total;
  }

  double get _change {
    return _amountPaid - _totalAmount;
  }

  void _updateQuantity(String productId, int delta) {
    setState(() {
      final currentQuantity = _productQuantities[productId] ?? 0;
      final newQuantity = currentQuantity + delta;
      if (newQuantity >= 0) {
        _productQuantities[productId] = newQuantity;
      }
    });
  }

  Future<void> _takePhoto() async {
    final ImagePicker picker = ImagePicker();
    final XFile? photo = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
    );

    if (photo != null) {
      setState(() {
        _photoEvidence = File(photo.path);
      });
    }
  }

  void _showSalesDialog() {
    if (_loadingProducts) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cargando productos...', style: GoogleFonts.poppins()),
          backgroundColor: AppColors.info,
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'Venta de Tostadas',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Productos
                  ..._products.map((product) {
                    final quantity = _productQuantities[product.id] ?? 0;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      product.name,
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
                                      ),
                                    ),
                                    Text(
                                      '\$${product.price.toStringAsFixed(2)}',
                                      style: GoogleFonts.poppins(
                                        color: AppColors.textSecondary,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${quantity}',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              CustomButton(
                                text: '-',
                                onPressed: () {
                                  setDialogState(() {
                                    _updateQuantity(product.id, -1);
                                  });
                                },
                                width: 50,
                                height: 40,
                                backgroundColor: AppColors.error,
                              ),
                              CustomButton(
                                text: '+',
                                onPressed: () {
                                  setDialogState(() {
                                    _updateQuantity(product.id, 1);
                                  });
                                },
                                width: 50,
                                height: 40,
                                backgroundColor: AppColors.success,
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),

                  const SizedBox(height: 16),

                  // Total
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total:',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          '\$${_totalAmount.toStringAsFixed(2)}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 18,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Método de pago
                  Text(
                    '¿Cómo paga el cliente?',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButton<String>(
                    value: _paymentMethod,
                    isExpanded: true,
                    items: ['Efectivo', 'Tarjeta', 'Transferencia', 'Crédito']
                        .map((method) {
                      return DropdownMenuItem(
                        value: method,
                        child: Text(method),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setDialogState(() {
                        _paymentMethod = value!;
                        if (_paymentMethod != 'Efectivo') {
                          _amountPaid = _totalAmount;
                          _amountPaidController.text =
                              _totalAmount.toStringAsFixed(2);
                          print(
                              '💰 [PAGO] Método: $_paymentMethod, Monto automático: $_amountPaid');
                        } else {
                          // Al cambiar a efectivo, limpiar el campo
                          _amountPaid = 0.0;
                          _amountPaidController.clear();
                          print('💰 [PAGO] Cambiado a efectivo, campo limpio');
                        }
                      });
                    },
                  ),

                  const SizedBox(height: 16),

                  // Cantidad pagada (solo para efectivo)
                  if (_paymentMethod == 'Efectivo') ...[
                    Text(
                      '¿Con cuánto paga el cliente?',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _amountPaidController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: 'Ej: 50.00',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        prefixText: '\$',
                      ),
                      onChanged: (value) {
                        setDialogState(() {
                          _amountPaid = double.tryParse(value) ?? 0.0;
                        });
                      },
                    ),
                    if (_amountPaid > 0) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _change >= 0
                              ? AppColors.success.withOpacity(0.1)
                              : AppColors.error.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Cambio:',
                              style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '\$${_change.toStringAsFixed(2)}',
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                color: _change >= 0
                                    ? AppColors.success
                                    : AppColors.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancelar',
                style: GoogleFonts.poppins(color: AppColors.textSecondary),
              ),
            ),
            CustomButton(
              text: 'Completar Venta',
              onPressed: _totalAmount > 0 ? _completeVisit : null,
              width: 120,
              height: 40,
            ),
          ],
        ),
      ),
    );
  }

  void _completeVisit() async {
    // Crear la venta
    final sales = <app_route.Sale>[];
    for (var entry in _productQuantities.entries) {
      if (entry.value > 0) {
        final product = ProductService.getProductById(entry.key);
        if (product != null) {
          sales.add(app_route.Sale(
            productId: product.id,
            productName: product.name,
            quantity: entry.value,
            price: product.price,
            total: product.price * entry.value,
            notes: 'Pago: $_paymentMethod',
          ));
        }
      }
    }

    if (sales.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Agrega al menos un producto para vender',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    // Debug de valores antes de crear venta
    print('💰 [VENTA DEBUG] Método: $_paymentMethod');
    print('💰 [VENTA DEBUG] Total: $_totalAmount');
    print('💰 [VENTA DEBUG] Monto pagado: $_amountPaid');
    print('💰 [VENTA DEBUG] Cambio calculado: $_change');

    // Crear venta real y registrar historial con detalle
    final ventaId = await RouteService.createSale(
      clientId: _client.clientId,
      sales: sales,
      metodoPago: _paymentMethod,
      montoPagado: _paymentMethod == 'Efectivo' ? _amountPaid : null,
      cambio: _paymentMethod == 'Efectivo' ? _change : null,
    );

    if (ventaId == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo guardar la venta. Revisa tu conexión o vuelve a intentar.',
              style: GoogleFonts.poppins(),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    // Guardar temporalmente efectivo y cambio ANTES de limpiar estado
    final String metodoPagoUsado = _paymentMethod;
    final double montoPagadoUsado = _amountPaid;
    final double cambioUsado = _change;

    // Limpiar campos después de la venta y reflejar en UI
    setState(() {
      _client = _client.copyWith(sales: [..._client.sales, ...sales]);
      _hasSaleOrClosed = true;
      for (var key in _productQuantities.keys) {
        _productQuantities[key] = 0;
      }
      _amountPaid = 0.0;
      _amountPaidController.clear();
    });

    // Mostrar mensaje de éxito y opciones de impresión
    final totalSale = sales.fold<double>(0.0, (sum, s) => sum + s.total);
    if (mounted) {
      // Cerrar el diálogo de venta primero
      Navigator.of(context).pop();

      // Mostrar diálogo de opciones de impresión
      _showPrintOptions(ventaId, sales, totalSale, metodoPagoUsado,
          montoPagadoUsado, cambioUsado);
    }
  }

  void _showPrintOptions(String ventaId, List<app_route.Sale> sales,
      double total, String metodoPago, double montoPagado, double cambio) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          '¡Venta Registrada!',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle,
              color: AppColors.success,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              'Venta #$ventaId',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w600,
                fontSize: 18,
              ),
            ),
            Text(
              'Total: \$${total.toStringAsFixed(2)}',
              style: GoogleFonts.poppins(
                fontSize: 16,
                color: AppColors.textSecondary,
              ),
            ),
            if (metodoPago == 'Efectivo')
              Text(
                'Pago con: \$${montoPagado.toStringAsFixed(2)}  |  Cambio: \$${cambio.toStringAsFixed(2)}',
                style: GoogleFonts.poppins(
                    fontSize: 14, color: AppColors.textSecondary),
              ),
            const SizedBox(height: 16),
            Text(
              '¿Deseas imprimir el ticket?',
              style: GoogleFonts.poppins(),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'No Imprimir',
              style: GoogleFonts.poppins(color: AppColors.textSecondary),
            ),
          ),
          if (!PrinterService.isConnected)
            CustomButton(
              text: 'Configurar',
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => const PrinterScreen(),
                  ),
                );
              },
              width: 100,
              height: 36,
              backgroundColor: AppColors.info,
              icon: Icons.settings,
            ),
          CustomButton(
            text: 'Imprimir',
            onPressed: PrinterService.isConnected
                ? () => _printTicket(
                    ventaId, sales, total, metodoPago, montoPagado, cambio)
                : null,
            width: 100,
            height: 36,
            backgroundColor: AppColors.success,
            icon: Icons.print,
          ),
        ],
      ),
    );
  }

  Future<void> _printTicket(
      String ventaId,
      List<app_route.Sale> sales,
      double total,
      String metodoPago,
      double montoPagado,
      double cambio) async {
    // Generar ticket
    final productos = sales
        .map((sale) => {
              'nombre': sale.productName,
              'cantidad': sale.quantity,
              'precio': sale.price,
            })
        .toList();

    bool allPrintingSuccessful = true;
    int ticketsToprint = metodoPago == 'Crédito' ? 2 : 1;

    for (int i = 0; i < ticketsToprint; i++) {
      // Generar ticket con información específica
      String observaciones = 'Venta realizada desde la app móvil';
      if (metodoPago == 'Crédito') {
        observaciones +=
            i == 0 ? '\n--- COPIA CLIENTE ---' : '\n--- COPIA VENDEDOR ---';
      }

      // Debug para ticket
      print('🎫 [TICKET DEBUG] Método: $metodoPago');
      print('🎫 [TICKET DEBUG] Total: $total');
      print('🎫 [TICKET DEBUG] Monto pagado: $montoPagado');
      print('🎫 [TICKET DEBUG] Cambio: $cambio');

      final ticketContent = PrinterService.generateSalesTicket(
        ventaId: ventaId,
        codigo: 'V-$ventaId',
        total: total,
        metodoPago: metodoPago,
        productos: productos,
        cliente: _client,
        observaciones: observaciones,
        montoPagado: metodoPago == 'Efectivo' ? montoPagado : null,
        cambio: metodoPago == 'Efectivo' ? cambio : null,
      );

      // Imprimir ticket
      final success = await PrinterService.printTicket(ticketContent);

      if (!success) {
        allPrintingSuccessful = false;
        break;
      }

      // Si es crédito y hay más tickets por imprimir, esperar un momento
      if (metodoPago == 'Crédito' && i < ticketsToprint - 1) {
        await Future.delayed(const Duration(seconds: 2));
      }
    }

    if (mounted) {
      Navigator.of(context).pop(); // Cerrar diálogo de impresión

      String message;
      if (metodoPago == 'Crédito') {
        message = allPrintingSuccessful
            ? 'Tickets impresos correctamente (Cliente y Vendedor)'
            : 'Error al imprimir tickets de crédito';
      } else {
        message = allPrintingSuccessful
            ? 'Ticket impreso correctamente'
            : 'Error al imprimir ticket';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, style: GoogleFonts.poppins()),
          backgroundColor:
              allPrintingSuccessful ? AppColors.success : AppColors.error,
          duration: Duration(seconds: metodoPago == 'Crédito' ? 4 : 3),
        ),
      );
    }
  }

  void _completeVisitAndMoveToNext() async {
    // Marcar la visita como completada
    await RouteService.updateClientVisit(
      _client.clientId,
      app_route.VisitStatus.completed,
    );

    // El estado ya se guardó en updateClientVisit

    // Regresar a la ruta con estado completado
    Navigator.of(context).pop({
      'status': 'completed',
      'message': 'Visita completada - Pasando al siguiente cliente',
      'color': 'success',
    });
  }

  Future<void> _createDevolucionFormal(
    String productId,
    String productName,
    int quantity,
    String lote,
    String? reason,
    String? photoPath,
  ) async {
    final user = AuthService.currentUser;
    if (user == null) return;

    // Buscar lote_id desde el lote número
    final lotes = await ProductService.fetchLotesDisponibles();
    final loteData = lotes.firstWhere(
      (l) =>
          l['numero_lote'] == lote && l['id_producto'].toString() == productId,
      orElse: () => <String, dynamic>{},
    );
    final loteId = loteData['id']?.toString();

    if (loteId == null) {
      // Si no encontramos el lote, solo registrar en historial
      final zonaId = RouteService.getZoneIdForClient(_client.clientId);
      await RouteService.sendHistorialEvent(
        accion: 'DEVOLUCION',
        descripcion: jsonEncode({
          'product_id': productId,
          'product_name': productName,
          'quantity': quantity,
          'lot': lote,
          if (reason?.isNotEmpty == true) 'reason': reason,
        }),
        clienteId: int.tryParse(_client.clientId),
        zonaId: zonaId,
        rutaId: RouteService.getRutaIdForClient(_client.clientId),
      );
      return;
    }

    // Crear devolución formal
    final uri = Uri.parse('${RouteService.baseUrl}?action=devoluciones.crear');
    final res = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'vendedor_id': int.tryParse(user.id) ?? user.id,
        'lote_id': int.tryParse(loteId) ?? loteId,
        'cantidad': quantity,
        'motivo': reason ?? 'Devolución desde app móvil',
      }),
    );

    String? devolucionId;
    if (res.statusCode == 200) {
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (json['status'] == 'success') {
        devolucionId = json['devolucion_id']?.toString();
      }
    }

    // Subir imagen si existe
    String? imagenUrl;
    if (photoPath != null) {
      try {
        print('📸 [DEVOLUCIÓN] Subiendo imagen...');
        print('📸 [DEVOLUCIÓN] Ruta del archivo: $photoPath');
        final photoFile = File(photoPath);
        print('📸 [DEVOLUCIÓN] Archivo existe: ${await photoFile.exists()}');
        if (await photoFile.exists()) {
          print(
              '📸 [DEVOLUCIÓN] Tamaño del archivo: ${await photoFile.length()} bytes');
        }
        imagenUrl = await RouteService.uploadImage(photoFile);
        print('📸 [DEVOLUCIÓN] URL obtenida: $imagenUrl');
      } catch (e) {
        print('📸 [DEVOLUCIÓN] Error subiendo imagen: $e');
      }
    } else {
      print('📸 [DEVOLUCIÓN] No hay foto para subir (photoPath es null)');
    }

    // Registrar en historial con devolucion_id e imagen
    final zonaId = RouteService.getZoneIdForClient(_client.clientId);
    await RouteService.sendHistorialEvent(
      accion: 'DEVOLUCION',
      descripcion: jsonEncode({
        'product_id': productId,
        'product_name': productName,
        'quantity': quantity,
        'lot': lote,
        'lote_id': loteId,
        if (reason?.isNotEmpty == true) 'reason': reason,
        if (devolucionId != null) 'devolucion_id': devolucionId,
        if (photoPath != null)
          'foto_evidencia': photoPath != null ? 'Si' : 'No',
      }),
      imagenUrl: imagenUrl,
      clienteId: int.tryParse(_client.clientId),
      zonaId: zonaId,
      rutaId: RouteService.getRutaIdForClient(_client.clientId),
    );

    // Si se creó la devolución exitosamente, mostrar opciones de impresión
    if (devolucionId != null && mounted) {
      _showReturnPrintOptions(devolucionId, productName, quantity, lote,
          reason ?? 'Sin motivo especificado');
    }
  }

  void _showReturnPrintOptions(String devolucionId, String productName,
      int quantity, String lote, String reason) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(
            '✅ Devolución Registrada',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              color: AppColors.success,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.assignment_return,
                size: 64,
                color: AppColors.success,
              ),
              const SizedBox(height: 16),
              Text(
                'Devolución registrada exitosamente',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Producto: $productName\nCantidad: $quantity\nLote: $lote',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                CustomButton(
                  text: 'Omitir',
                  onPressed: () => Navigator.of(context).pop(),
                  backgroundColor: AppColors.textSecondary,
                  width: 80,
                  height: 40,
                ),
                CustomButton(
                  text: 'Configuración',
                  onPressed: PrinterService.isConnected
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => const PrinterScreen(),
                            ),
                          );
                        },
                  backgroundColor: AppColors.secondary,
                  width: 120,
                  height: 40,
                  icon: Icons.settings,
                ),
                CustomButton(
                  text: 'Imprimir',
                  onPressed: PrinterService.isConnected
                      ? () => _printBothReturnTicketsFromDialog(
                          devolucionId, productName, quantity, lote, reason)
                      : null,
                  width: 100,
                  height: 40,
                  backgroundColor: AppColors.success,
                  icon: Icons.print,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _printReturnTicket(String devolucionId, String productName,
      int quantity, String lote, String reason) async {
    final ticketContent = PrinterService.generateReturnTicket(
      devolucionId: devolucionId,
      productName: productName,
      quantity: quantity,
      lote: lote,
      reason: reason,
      cliente: _client,
      observaciones: 'Devolución registrada desde la app móvil',
    );

    final success = await PrinterService.printTicket(ticketContent);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? 'Ticket de devolución impreso correctamente'
                : 'Error al imprimir ticket de devolución',
            style: GoogleFonts.poppins(),
          ),
          backgroundColor: success ? AppColors.success : AppColors.error,
        ),
      );
    }
  }

  Future<void> _printBothReturnTicketsFromDialog(String devolucionId,
      String productName, int quantity, String lote, String reason) async {
    Navigator.of(context).pop(); // Cerrar diálogo primero
    await _printBothReturnTickets(
        devolucionId, productName, quantity, lote, reason);
  }

  Future<void> _printBothReturnTickets(String devolucionId, String productName,
      int quantity, String lote, String reason) async {
    bool allPrintingSuccessful = true;

    // Imprimir ticket de devolución
    final returnTicketContent = PrinterService.generateReturnTicket(
      devolucionId: devolucionId,
      productName: productName,
      quantity: quantity,
      lote: lote,
      reason: reason,
      cliente: _client,
      observaciones:
          'Devolución registrada desde la app móvil\n--- TICKET DEVOLUCIÓN ---',
    );

    final returnSuccess = await PrinterService.printTicket(returnTicketContent);
    if (!returnSuccess) allPrintingSuccessful = false;

    // Esperar un momento entre impresiones
    if (returnSuccess) {
      await Future.delayed(const Duration(seconds: 3));

      // Imprimir ticket de cambio
      final exchangeTicketContent = PrinterService.generateExchangeTicket(
        devolucionId: devolucionId,
        productName: productName,
        quantity: quantity,
        lote: 'NUEVO-$lote',
        cliente: _client,
        observaciones:
            'Producto de cambio por devolución\n--- TICKET CAMBIO ---',
      );

      final exchangeSuccess =
          await PrinterService.printTicket(exchangeTicketContent);
      if (!exchangeSuccess) allPrintingSuccessful = false;
    }

    if (mounted) {
      String message = allPrintingSuccessful
          ? 'Tickets de devolución y cambio impresos correctamente'
          : 'Error al imprimir uno o ambos tickets';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message, style: GoogleFonts.poppins()),
          backgroundColor:
              allPrintingSuccessful ? AppColors.success : AppColors.error,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _showStockDialog() async {
    if (_loadingProducts) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cargando productos...', style: GoogleFonts.poppins()),
          backgroundColor: AppColors.info,
        ),
      );
      return;
    }

    final rootContext = context;
    final formKey = GlobalKey<FormState>();
    String? selectedProductId;
    String? selectedProductName;
    String? selectedLoteId;
    String? selectedLoteNumero;
    int cantidad = 0;
    final observacionesController = TextEditingController();

    // Cargar lotes disponibles
    final lotes = await ProductService.fetchLotesDisponibles();
    print('🔍 [STOCK DEBUG] Lotes cargados del API: ${lotes.length}');
    for (var lote in lotes) {
      print(
          '🔍 [STOCK DEBUG] - Lote: ${lote['numero_lote']} (ID: ${lote['id']}, Producto: ${lote['id_producto']})');
    }

    await showDialog(
      context: rootContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(
            'Registrar Stock del Cliente',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Producto
                    Text('Producto',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: selectedProductId,
                      isExpanded: true,
                      items: _products.map<DropdownMenuItem<String>>((p) {
                        return DropdownMenuItem(
                          value: p.id,
                          child: Text(
                              '${p.name} (\$${p.price.toStringAsFixed(2)})'),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setDialogState(() {
                          selectedProductId = value;
                          final product = value != null
                              ? ProductService.getProductById(value)
                              : null;
                          selectedProductName = product?.name;
                          selectedLoteId = null;
                          selectedLoteNumero = null;
                        });
                      },
                      validator: (value) =>
                          value == null ? 'Selecciona un producto' : null,
                    ),

                    const SizedBox(height: 16),

                    // Lote
                    if (selectedProductId != null) ...[
                      Text('Número de Lote',
                          style:
                              GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      TextFormField(
                        onChanged: (value) {
                          setDialogState(() {
                            print('🔍 [STOCK DEBUG] Buscando lote: "$value"');
                            print(
                                '🔍 [STOCK DEBUG] Producto seleccionado: $selectedProductId');

                            // Buscar el lote con mayor coincidencia
                            final productLotes = lotes
                                .where((l) =>
                                    l['id_producto'].toString() ==
                                    selectedProductId)
                                .toList();

                            print(
                                '🔍 [STOCK DEBUG] Lotes del producto: ${productLotes.length}');
                            for (var lote in productLotes) {
                              print(
                                  '🔍 [STOCK DEBUG] - Lote: ${lote['numero_lote']} (ID: ${lote['id']})');
                            }

                            if (value.trim().isNotEmpty) {
                              // Buscar coincidencias exactas primero
                              var exactMatch = productLotes.firstWhere(
                                (l) =>
                                    l['numero_lote']
                                        ?.toString()
                                        .toLowerCase() ==
                                    value.toLowerCase(),
                                orElse: () => <String, dynamic>{},
                              );

                              print(
                                  '🔍 [STOCK DEBUG] Coincidencia exacta: ${exactMatch.isNotEmpty}');
                              if (exactMatch.isNotEmpty) {
                                print(
                                    '🔍 [STOCK DEBUG] ✅ Encontrado exacto: ${exactMatch['numero_lote']}');
                                selectedLoteId = exactMatch['id'].toString();
                                selectedLoteNumero =
                                    exactMatch['numero_lote']?.toString();
                              } else {
                                // Buscar coincidencias parciales
                                var partialMatch = productLotes.firstWhere(
                                  (l) =>
                                      l['numero_lote']
                                          ?.toString()
                                          .toLowerCase()
                                          .contains(value.toLowerCase()) ==
                                      true,
                                  orElse: () => <String, dynamic>{},
                                );

                                print(
                                    '🔍 [STOCK DEBUG] Coincidencia parcial: ${partialMatch.isNotEmpty}');
                                if (partialMatch.isNotEmpty) {
                                  print(
                                      '🔍 [STOCK DEBUG] ✅ Encontrado parcial: ${partialMatch['numero_lote']}');
                                  selectedLoteId =
                                      partialMatch['id'].toString();
                                  selectedLoteNumero =
                                      partialMatch['numero_lote']?.toString();
                                } else {
                                  print(
                                      '🔍 [STOCK DEBUG] ❌ No se encontró lote');
                                  selectedLoteId = null;
                                  selectedLoteNumero = null;
                                }
                              }
                            } else {
                              print(
                                  '🔍 [STOCK DEBUG] Campo vacío, limpiando selección');
                              selectedLoteId = null;
                              selectedLoteNumero = null;
                            }

                            print(
                                '🔍 [STOCK DEBUG] Resultado final: ID=$selectedLoteId, Numero=$selectedLoteNumero');
                          });
                        },
                        decoration: InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: 'Ej. 004-23-25',
                          suffixIcon: selectedLoteId != null
                              ? Icon(Icons.check_circle, color: Colors.green)
                              : Icon(Icons.search),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Ingresa el número de lote';
                          }
                          if (selectedLoteId == null) {
                            return 'Lote no encontrado';
                          }
                          return null;
                        },
                      ),

                      // Mostrar información del lote seleccionado
                      if (selectedLoteId != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.green.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.green),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle,
                                  color: Colors.green, size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Lote: ${selectedLoteNumero}',
                                  style: GoogleFonts.poppins(
                                      fontSize: 12, color: Colors.green[700]),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),
                    ],

                    // Cantidad
                    Text('Cantidad',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        CustomButton(
                          text: '-',
                          onPressed: () {
                            setDialogState(() {
                              if (cantidad > 0) cantidad--;
                            });
                          },
                          width: 50,
                          height: 40,
                          backgroundColor: AppColors.error,
                        ),
                        const SizedBox(width: 12),
                        Text('$cantidad',
                            style: GoogleFonts.poppins(
                                fontSize: 18, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 12),
                        CustomButton(
                          text: '+',
                          onPressed: () {
                            setDialogState(() {
                              cantidad++;
                            });
                          },
                          width: 50,
                          height: 40,
                          backgroundColor: AppColors.success,
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Observaciones
                    Text('Observaciones (opcional)',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: observacionesController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Ej. Stock inicial del día',
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text('Cancelar',
                  style: GoogleFonts.poppins(color: AppColors.textSecondary)),
            ),
            CustomButton(
              text: 'Guardar Stock',
              onPressed: () async {
                if (formKey.currentState!.validate() &&
                    cantidad > 0 &&
                    selectedProductId != null &&
                    selectedLoteId != null) {
                  // Crear registro de stock en API
                  await _createStockRecord(
                    selectedProductId!,
                    selectedProductName ?? '',
                    selectedLoteId!,
                    selectedLoteNumero ?? '',
                    cantidad,
                    observacionesController.text.trim(),
                  );

                  Navigator.of(dialogContext).pop();
                  if (mounted) {
                    setState(() {
                      _hasSaleOrClosed = true;
                    });
                    ScaffoldMessenger.of(rootContext).showSnackBar(
                      SnackBar(
                        content: Text('Stock registrado',
                            style: GoogleFonts.poppins()),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  }
                }
              },
              width: 140,
              height: 44,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createStockRecord(
    String productId,
    String productName,
    String loteId,
    String loteNumero,
    int cantidad,
    String observaciones,
  ) async {
    final user = AuthService.currentUser;
    if (user == null) return;

    // Crear registro de stock
    final uri = Uri.parse('${RouteService.baseUrl}?action=stock.guardar');
    final res = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'vendedor_id': int.tryParse(user.id) ?? user.id,
        'cliente_id': int.tryParse(_client.clientId) ?? _client.clientId,
        'numero_lote': loteNumero,
        'cantidad': cantidad,
        'observaciones': observaciones,
      }),
    );

    String? stockId;
    if (res.statusCode == 200) {
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (json['status'] == 'success') {
        stockId = json['stock_id']?.toString();
      }
    }

    // Registrar en historial
    final zonaId = RouteService.getZoneIdForClient(_client.clientId);
    await RouteService.sendHistorialEvent(
      accion: 'STOCK',
      descripcion: jsonEncode({
        'product_id': productId,
        'product_name': productName,
        'numero_lote': loteNumero,
        'cantidad': cantidad,
        if (observaciones.isNotEmpty) 'observaciones': observaciones,
        if (stockId != null) 'stock_id': stockId,
      }),
      clienteId: int.tryParse(_client.clientId),
      zonaId: zonaId,
      rutaId: RouteService.getRutaIdForClient(_client.clientId),
    );
  }

  Future<void> _markAsClosedAsync() async {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'Establecimiento Cerrado',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.store,
                size: 64,
                color: AppColors.warning,
              ),
              const SizedBox(height: 16),
              Text(
                '¿Confirmar que el establecimiento está cerrado?',
                style: GoogleFonts.poppins(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                'Puedes tomar una foto como evidencia ',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (_photoEvidence != null) ...[
                Container(
                  height: 120,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      _photoEvidence!,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              CustomButton(
                text:
                    _photoEvidence != null ? 'Tomar Nueva Foto' : 'Tomar Foto',
                onPressed: () async {
                  final ImagePicker picker = ImagePicker();
                  final XFile? photo = await picker.pickImage(
                    source: ImageSource.camera,
                    imageQuality: 80,
                  );

                  if (photo != null) {
                    setState(() {
                      _photoEvidence = File(photo.path);
                    });
                    setDialogState(() {}); // Actualizar el diálogo
                  }
                },
                width: double.infinity,
                height: 40,
                backgroundColor: AppColors.primary,
                icon: Icons.camera_alt,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancelar',
                style: GoogleFonts.poppins(color: AppColors.textSecondary),
              ),
            ),
            CustomButton(
              text: 'Confirmar',
              onPressed: () async {
                print('🏪 [CERRADO] Confirmando establecimiento cerrado...');
                print('🏪 [CERRADO] - Foto tomada: ${_photoEvidence != null}');

                // updateClientVisit ahora maneja todo: historial, imagen y persistencia
                await RouteService.updateClientVisit(
                  _client.clientId,
                  app_route.VisitStatus.closed,
                  notes: _photoEvidence != null
                      ? 'Establecimiento cerrado - Foto tomada como evidencia'
                      : 'Establecimiento cerrado - Sin foto',
                  photoUrl: _photoEvidence?.path,
                  photoFile: _photoEvidence,
                );
                if (mounted) {
                  setState(() {
                    _client =
                        _client.copyWith(status: app_route.VisitStatus.closed);
                    _hasSaleOrClosed = true;
                  });
                  Navigator.of(context).pop();
                  // Al estar cerrado, avanzar automáticamente
                  _completeVisitAndMoveToNext();
                }
              },
              backgroundColor: AppColors.warning,
            ),
          ],
        ),
      ),
    );
  }

  void _cancelVisit() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            'Cancelar Visita',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Motivo de la cancelación:',
                style: GoogleFonts.poppins(fontSize: 16),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _cancelReasonController,
                decoration: InputDecoration(
                  hintText:
                      'Ej: Cliente no quiso el producto, horario incorrecto, etc.',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  labelText: 'Especifica el motivo',
                ),
                maxLines: 3,
                onChanged: (value) {
                  setDialogState(
                      () {}); // Actualizar el diálogo cuando cambie el texto
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancelar',
                style: GoogleFonts.poppins(color: AppColors.textSecondary),
              ),
            ),
            CustomButton(
              text: 'Confirmar',
              onPressed: _cancelReasonController.text.isNotEmpty
                  ? () async {
                      print(
                          '❌ [CANCELAR] Cancelando visita: ${_cancelReasonController.text}');

                      // updateClientVisit ahora maneja todo: historial y persistencia
                      await RouteService.updateClientVisit(
                        _client.clientId,
                        app_route.VisitStatus.cancelled,
                        notes: _cancelReasonController.text,
                      );
                      Navigator.of(context).pop();
                      Navigator.of(context).pop({
                        'status': 'cancelled',
                        'message':
                            'Visita cancelada: ${_cancelReasonController.text} - Pasando al siguiente cliente',
                        'color': 'error',
                      });
                    }
                  : null,
              backgroundColor: AppColors.error,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReturnDialog() async {
    final rootContext = context;
    final formKey = GlobalKey<FormState>();
    String? selectedProductId;
    String? selectedProductName;
    int quantity = 0;
    final lotController = TextEditingController();
    final reasonController = TextEditingController();
    File? returnPhoto;

    await showDialog(
      context: rootContext,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(
            'Registrar Devolución',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Producto
                    Text('Producto',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: selectedProductId,
                      isExpanded: true,
                      items: _products.map<DropdownMenuItem<String>>((p) {
                        return DropdownMenuItem(
                          value: p.id,
                          child: Text(
                              '${p.name} (\$${p.price.toStringAsFixed(2)})'),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setDialogState(() {
                          selectedProductId = value;
                          final product = value != null
                              ? ProductService.getProductById(value)
                              : null;
                          selectedProductName = product?.name;
                        });
                      },
                      validator: (value) =>
                          value == null ? 'Selecciona un producto' : null,
                    ),

                    const SizedBox(height: 16),

                    // Cantidad
                    Text('Cantidad',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        CustomButton(
                          text: '-',
                          onPressed: () {
                            setDialogState(() {
                              if (quantity > 0) quantity--;
                            });
                          },
                          width: 50,
                          height: 40,
                          backgroundColor: AppColors.error,
                        ),
                        const SizedBox(width: 12),
                        Text('$quantity',
                            style: GoogleFonts.poppins(
                                fontSize: 18, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 12),
                        CustomButton(
                          text: '+',
                          onPressed: () {
                            setDialogState(() {
                              quantity++;
                            });
                          },
                          width: 50,
                          height: 40,
                          backgroundColor: AppColors.success,
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Lote
                    Text('Lote',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: lotController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Ej. LOTE-1234',
                      ),
                      validator: (value) => (value == null || value.isEmpty)
                          ? 'Ingresa el lote'
                          : null,
                    ),

                    const SizedBox(height: 16),

                    // Motivo (opcional)
                    Text('Motivo (opcional)',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: reasonController,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Describe el motivo (caducado, dañado, etc.)',
                      ),
                      maxLines: 2,
                    ),

                    const SizedBox(height: 16),

                    // Foto evidencia
                    Text('Foto de evidencia',
                        style:
                            GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 120,
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: returnPhoto == null
                                ? Center(
                                    child: Text(
                                      'Sin foto',
                                      style: GoogleFonts.poppins(
                                          color: AppColors.textSecondary),
                                    ),
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(returnPhoto!,
                                        fit: BoxFit.cover),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        CustomButton(
                          text: 'Tomar Foto',
                          onPressed: () async {
                            try {
                              print(
                                  '📸 [DEVOLUCIÓN] Iniciando captura de foto...');
                              final picker = ImagePicker();
                              final xfile = await picker.pickImage(
                                  source: ImageSource.camera, imageQuality: 80);
                              if (xfile != null) {
                                print(
                                    '📸 [DEVOLUCIÓN] Foto tomada: ${xfile.path}');
                                print(
                                    '📸 [DEVOLUCIÓN] Tamaño del archivo: ${await File(xfile.path).length()} bytes');
                                setDialogState(() {
                                  returnPhoto = File(xfile.path);
                                });
                                print(
                                    '📸 [DEVOLUCIÓN] Estado actualizado, returnPhoto != null: ${returnPhoto != null}');
                                print(
                                    '📸 [DEVOLUCIÓN] returnPhoto.path: ${returnPhoto?.path}');
                              } else {
                                print(
                                    '📸 [DEVOLUCIÓN] No se tomó foto (xfile es null)');
                              }
                            } catch (e) {
                              print('📸 [DEVOLUCIÓN] Error tomando foto: $e');
                              if (mounted) {
                                ScaffoldMessenger.of(rootContext).showSnackBar(
                                  SnackBar(
                                    content: Text('Error al tomar foto: $e',
                                        style: GoogleFonts.poppins()),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                              }
                            }
                          },
                          width: 120,
                          height: 44,
                          backgroundColor: AppColors.primary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text('Cancelar',
                  style: GoogleFonts.poppins(color: AppColors.textSecondary)),
            ),
            CustomButton(
              text: 'Guardar',
              onPressed: () async {
                print('💾 [DEVOLUCIÓN] Intentando guardar...');
                print(
                    '💾 [DEVOLUCIÓN] - Form valid: ${formKey.currentState?.validate()}');
                print(
                    '💾 [DEVOLUCIÓN] - Quantity > 0: ${quantity > 0} (quantity: $quantity)');
                print(
                    '💾 [DEVOLUCIÓN] - Product selected: ${selectedProductId != null} (id: $selectedProductId)');
                print('💾 [DEVOLUCIÓN] - Photo taken: ${returnPhoto != null}');

                if (formKey.currentState!.validate() &&
                    quantity > 0 &&
                    selectedProductId != null) {
                  // La foto ahora es opcional
                  if (returnPhoto == null) {
                    print(
                        '💾 [DEVOLUCIÓN] ⚠️ Sin foto, pero continuando (opcional)');
                  }
                  print(
                      '💾 [DEVOLUCIÓN] ✅ Todas las validaciones pasaron, guardando...');
                  FocusScope.of(rootContext).unfocus();
                  // Crear devolución formal en API
                  print(
                      '💾 [DEVOLUCIÓN] Llamando _createDevolucionFormal con:');
                  print('💾 [DEVOLUCIÓN] - ProductId: $selectedProductId');
                  print('💾 [DEVOLUCIÓN] - ProductName: $selectedProductName');
                  print('💾 [DEVOLUCIÓN] - Quantity: $quantity');
                  print('💾 [DEVOLUCIÓN] - Lote: ${lotController.text.trim()}');
                  print(
                      '💾 [DEVOLUCIÓN] - Reason: ${reasonController.text.trim()}');
                  print('💾 [DEVOLUCIÓN] - Photo path: ${returnPhoto?.path}');
                  await _createDevolucionFormal(
                    selectedProductId!,
                    selectedProductName ?? '',
                    quantity,
                    lotController.text.trim(),
                    reasonController.text.trim().isEmpty
                        ? null
                        : reasonController.text.trim(),
                    returnPhoto?.path,
                  );

                  RouteService.addReturnItem(
                    _client.clientId,
                    productId: selectedProductId!,
                    productName: selectedProductName ?? '',
                    quantity: quantity,
                    lot: lotController.text.trim(),
                    reason: reasonController.text.trim().isEmpty
                        ? null
                        : reasonController.text.trim(),
                    photoUrl: returnPhoto?.path,
                  );
                  Navigator.of(dialogContext).pop();
                  setState(() {
                    _client = RouteService.getTodayRoute()
                        .clients
                        .firstWhere((c) => c.clientId == _client.clientId);
                    _hasSaleOrClosed = true;
                  });
                  ScaffoldMessenger.of(rootContext).showSnackBar(
                    SnackBar(
                      content: Text('Devolución registrada',
                          style: GoogleFonts.poppins()),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              },
              width: 120,
              height: 44,
            ),
          ],
        ),
      ),
    );

    // No disponer controladores locales aquí para evitar uso tras rebuild inmediato del diálogo
    // Se liberarán cuando no existan más referencias.
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Visita al Cliente',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Información del cliente
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppColors.cardShadows,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.person,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _client.clientName,
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              _client.businessName,
                              style: GoogleFonts.poppins(
                                color: AppColors.textSecondary,
                                fontSize: 14,
                              ),
                            ),
                            if (_client.estimatedTime != null) ...[
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.access_time,
                                      size: 16, color: AppColors.textSecondary),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Hora estimada: ${_client.estimatedTime}',
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.location_on,
                          color: AppColors.textSecondary, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _client.address,
                          style: GoogleFonts.poppins(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(Icons.phone,
                          color: AppColors.textSecondary, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        _client.phone,
                        style: GoogleFonts.poppins(fontSize: 14),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Estado de la visita
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _getStatusColor(_client.status).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _getStatusColor(_client.status)),
              ),
              child: Column(
                children: [
                  Text(
                    'Estado de la Visita',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: _getStatusColor(_client.status),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _getStatusText(_client.status),
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (_client.arrivalTime != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Llegada: ${_client.arrivalTime}',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Acciones según el estado
            if (_client.status == app_route.VisitStatus.pending) ...[
              Row(
                children: [
                  Expanded(
                    child: CustomButton(
                      text: 'Llegué al Cliente',
                      onPressed: () async {
                        await RouteService.updateClientVisit(
                          _client.clientId,
                          app_route.VisitStatus.inProgress,
                        );
                        setState(() {
                          _client = _client.copyWith(
                              status: app_route.VisitStatus.inProgress);
                        });
                      },
                      width: double.infinity,
                      height: 50,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: CustomButton(
                      text: 'Ver ruta en el mapa',
                      onPressed: _openMapsRoute,
                      width: double.infinity,
                      height: 50,
                      backgroundColor: AppColors.info,
                      icon: Icons.map,
                    ),
                  ),
                ],
              ),
            ] else if (_client.status == app_route.VisitStatus.inProgress) ...[
              CustomButton(
                text: 'Stock',
                onPressed: _showStockDialog,
                width: double.infinity,
                height: 50,
                backgroundColor: AppColors.secondary,
                icon: Icons.inventory,
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: 'Vender Tostadas',
                onPressed: _showSalesDialog,
                width: double.infinity,
                height: 50,
                backgroundColor: AppColors.success,
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: 'Registrar Devolución',
                onPressed: _showReturnDialog,
                width: double.infinity,
                height: 50,
                backgroundColor: AppColors.info,
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: 'Establecimiento Cerrado',
                onPressed: _markAsClosedAsync,
                width: double.infinity,
                height: 50,
                backgroundColor: AppColors.warning,
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: 'Cancelar Visita',
                onPressed: _cancelVisit,
                width: double.infinity,
                height: 50,
                backgroundColor: AppColors.error,
              ),
              const SizedBox(height: 12),
              CustomButton(
                text: 'Pasar al Siguiente Cliente',
                onPressed:
                    _hasSaleOrClosed ? _completeVisitAndMoveToNext : null,
                width: double.infinity,
                height: 50,
                backgroundColor: AppColors.primary,
                icon: Icons.arrow_forward,
              ),
            ] else if (_client.status == app_route.VisitStatus.completed) ...[
              // Visita ya completada - solo mostrar información
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.success.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 48,
                      color: AppColors.success,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Visita Completada',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Esta visita ya fue procesada y no se puede modificar.',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_client.sales.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Venta registrada: \$${_client.sales.fold(0.0, (sum, sale) => sum + sale.total).toStringAsFixed(2)}',
                        style: GoogleFonts.poppins(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.success,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (_client.status == app_route.VisitStatus.cancelled) ...[
              // Visita cancelada - solo mostrar información
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.error.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.error),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.cancel,
                      size: 48,
                      color: AppColors.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Visita Cancelada',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: AppColors.error,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Esta visita fue cancelada y no se puede modificar.',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_client.notes != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Motivo: ${_client.notes}',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (_client.status == app_route.VisitStatus.closed) ...[
              // Establecimiento cerrado - solo mostrar información
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.warning),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.store,
                      size: 48,
                      color: AppColors.warning,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Establecimiento Cerrado',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: AppColors.warning,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Este establecimiento fue marcado como cerrado.',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Botón de regreso
            // CustomButton(
            //   text: 'Regresar a Mi Ruta',
            //   onPressed: () {
            //     Navigator.of(context).pop();
            //   },
            //   width: double.infinity,
            //   height: 50,
            //   backgroundColor: AppColors.secondary,
            // ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(app_route.VisitStatus status) {
    switch (status) {
      case app_route.VisitStatus.pending:
        return AppColors.warning;
      case app_route.VisitStatus.inProgress:
        return AppColors.primary;
      case app_route.VisitStatus.completed:
        return AppColors.success;
      case app_route.VisitStatus.cancelled:
        return AppColors.error;
      case app_route.VisitStatus.closed:
        return AppColors.textSecondary;
    }
  }

  String _getStatusText(app_route.VisitStatus status) {
    switch (status) {
      case app_route.VisitStatus.pending:
        return 'Pendiente';
      case app_route.VisitStatus.inProgress:
        return 'En Progreso';
      case app_route.VisitStatus.completed:
        return 'Completada';
      case app_route.VisitStatus.cancelled:
        return 'Cancelada';
      case app_route.VisitStatus.closed:
        return 'Cerrado';
    }
  }
}
