import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'dart:async';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(
    ChangeNotifierProvider(create: (_) => ThemeProvider(), child: MyApp()),
  );
}

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );
  await flutterLocalNotificationsPlugin.initialize(initializationSettings);
}

class ThemeProvider with ChangeNotifier {
  bool _isDarkMode = false;

  bool get isDarkMode => _isDarkMode;

  void toggleTheme(bool value) {
    _isDarkMode = value;
    notifyListeners();
  }
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        textTheme: GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        textTheme: GoogleFonts.poppinsTextTheme(Theme.of(context).textTheme),
      ),
      themeMode: themeProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: MainNavigationScreen(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  @override
  _MainNavigationScreenState createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;

  static final List<Widget> _widgetOptions = <Widget>[
    HomeScreen(),
    MuteZoneScreen(),
    ScheduleScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return Scaffold(
      backgroundColor:
          themeProvider.isDarkMode ? Colors.grey.shade900 : Colors.white,
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(255, 132, 186, 189),
        title: Text(
          'AutoMute',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: Center(child: _widgetOptions.elementAt(_selectedIndex)),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: const Color.fromARGB(255, 6, 101, 179),
        unselectedItemColor: const Color.fromARGB(255, 121, 121, 121),
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.map), label: 'Mute Zones'),
          BottomNavigationBarItem(
            icon: Icon(Icons.schedule),
            label: 'Schedules',
          ),
        ],
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _status = "Unknown";
  bool _isMuted = false;
  List<Map<String, Object>> _muteZones = [];
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  StreamSubscription<Position>? _positionStreamSubscription;

  @override
  void initState() {
    super.initState();
    _loadMuteZones();
    _loadSchedule();
    _checkLocationAndMute();
    _startLocationUpdates();
  }

  @override
  void dispose() {
    _positionStreamSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadMuteZones() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final zones = prefs.getStringList('mute_zones') ?? [];
    setState(() {
      _muteZones =
          zones.map((zone) {
            final parts = zone.split(',');
            return <String, Object>{
              "name": parts[0],
              "latitude": double.parse(parts[1]),
              "longitude": double.parse(parts[2]),
              "radius": double.parse(parts[3]),
            };
          }).toList();
    });
  }
  bool _isScheduledTime() {
  if (_startTime == null || _endTime == null) {
    return false;
  }

  final now = TimeOfDay.now();
  final startTime = _startTime!;
  final endTime = _endTime!;

  if (startTime.hour < endTime.hour || (startTime.hour == endTime.hour && startTime.minute < endTime.minute)) {
    return now.hour > startTime.hour || (now.hour == startTime.hour && now.minute >= startTime.minute) &&
           now.hour < endTime.hour || (now.hour == endTime.hour && now.minute <= endTime.minute);
  } else {
    return now.hour > startTime.hour || (now.hour == startTime.hour && now.minute >= startTime.minute) ||
           now.hour < endTime.hour || (now.hour == endTime.hour && now.minute <= endTime.minute);
  }
}
  Future<void> _loadSchedule() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final start = prefs.getString('start_time');
    final end = prefs.getString('end_time');
    if (start != null && end != null) {
      setState(() {
        _startTime = TimeOfDay(
          hour: int.parse(start.split(':')[0]),
          minute: int.parse(start.split(':')[1]),
        );
        _endTime = TimeOfDay(
          hour: int.parse(end.split(':')[0]),
          minute: int.parse(end.split(':')[1]),
        );
      });
    }
  }

  Future<void> _checkLocationAndMute() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      setState(() {
        _status = "Location services are disabled.";
      });
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        setState(() {
          _status = "Location permissions are denied.";
        });
        return;
      }
    }

    Position position = await Geolocator.getCurrentPosition();
    _updateMuteStatus(position);
  }

  void _startLocationUpdates() {
    final LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 100, // Update every 100 meters
    );

    _positionStreamSubscription = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen((Position position) {
      _updateMuteStatus(position);
    });
  }

  void _updateMuteStatus(Position position) {
  double latitude = position.latitude;
  double longitude = position.longitude;

  if (_isInMuteZone(latitude, longitude) || _isScheduledTime()) {
    _muteDevice();
    setState(() {
      _isMuted = true;
      _status = "Device is muted. Location: ($latitude, $longitude)";
    });
  } else {
    _unmuteDevice();
    setState(() {
      _isMuted = false;
      _status = "Device is unmuted. Location: ($latitude, $longitude)";
    });
  }
}
  Future<void> _muteDevice() async {
    try {
      await FlutterVolumeController.setVolume(0.0);
    } catch (e) {
      print("Error muting device: $e");
    }
  }

  Future<void> _unmuteDevice() async {
    try {
      await FlutterVolumeController.setVolume(1.0);
    } catch (e) {
      print("Error unmuting device: $e");
    }
  }

  bool _isInMuteZone(double lat, double lon) {
    for (var zone in _muteZones) {
      double zoneLat = zone["latitude"] as double;
      double zoneLon = zone["longitude"] as double;
      double radius = zone["radius"] as double;
      double distance = Geolocator.distanceBetween(lat, lon, zoneLat, zoneLon);
      if (distance <= radius * 1000) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return Scaffold(
      backgroundColor:
          themeProvider.isDarkMode ? Colors.grey.shade900 : Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: IconButton(
                  icon: Icon(
                    themeProvider.isDarkMode
                        ? Icons.nightlight_round
                        : Icons.wb_sunny,
                    color:
                        themeProvider.isDarkMode ? Colors.white : Colors.black,
                  ),
                  onPressed: () {
                    themeProvider.toggleTheme(!themeProvider.isDarkMode);
                  },
                ),
              ),
              SizedBox(height: 16),
              Center(
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: Duration(milliseconds: 500),
                      padding: EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color:
                            themeProvider.isDarkMode
                                ? Colors.grey.shade800
                                : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color:
                                themeProvider.isDarkMode
                                    ? Colors.black54
                                    : Colors.blue.shade100,
                            blurRadius: 10,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Icon(
                            _isMuted ? Icons.volume_off : Icons.volume_up,
                            size: 60,
                            color: _isMuted ? Colors.red : Colors.green,
                          ),
                          SizedBox(height: 16),
                          Text(
                            _status,
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              color:
                                  themeProvider.isDarkMode
                                      ? Colors.white
                                      : Colors.grey.shade700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 32),
              Text(
                "Mute Zones",
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color:
                      themeProvider.isDarkMode
                          ? Colors.white
                          : Colors.blue.shade800,
                ),
              ),
              SizedBox(height: 16),
              Expanded(
                child:
                    _muteZones.isEmpty
                        ? Center(
                          child: Text(
                            "No mute zones added yet.",
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              color:
                                  themeProvider.isDarkMode
                                      ? Colors.white
                                      : Colors.grey.shade700,
                            ),
                          ),
                        )
                        : ListView.builder(
                          itemCount: _muteZones.length,
                          itemBuilder: (context, index) {
                            final zone = _muteZones[index];
                            return Card(
                              elevation: 4,
                              margin: EdgeInsets.symmetric(vertical: 8),
                              color:
                                  themeProvider.isDarkMode
                                      ? Colors.grey.shade800
                                      : Colors.blue.shade50,
                              child: ListTile(
                                title: Text(
                                  zone["name"].toString(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 16,
                                    color:
                                        themeProvider.isDarkMode
                                            ? Colors.white
                                            : Colors.grey.shade700,
                                  ),
                                ),
                                subtitle: Text(
                                  "Lat: ${zone["latitude"]}, Lon: ${zone["longitude"]}, Radius: ${zone["radius"]} m",
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    color:
                                        themeProvider.isDarkMode
                                            ? Colors.white
                                            : Colors.grey.shade700,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
              ),
              SizedBox(height: 32),
              Text(
                "Schedules",
                style: GoogleFonts.poppins(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color:
                      themeProvider.isDarkMode
                          ? Colors.white
                          : Colors.blue.shade800,
                ),
              ),
              SizedBox(height: 16),
              _startTime != null && _endTime != null
                  ? Card(
                    elevation: 4,
                    color:
                        themeProvider.isDarkMode
                            ? Colors.grey.shade800
                            : Colors.blue.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              "Start Time",
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                color:
                                    themeProvider.isDarkMode
                                        ? Colors.white
                                        : Colors.grey.shade700,
                              ),
                            ),
                            subtitle: Text(
                              _startTime!.format(context),
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color:
                                    themeProvider.isDarkMode
                                        ? Colors.white
                                        : Colors.grey.shade700,
                              ),
                            ),
                          ),
                          ListTile(
                            title: Text(
                              "End Time",
                              style: GoogleFonts.poppins(
                                fontSize: 16,
                                color:
                                    themeProvider.isDarkMode
                                        ? Colors.white
                                        : Colors.grey.shade700,
                              ),
                            ),
                            subtitle: Text(
                              _endTime!.format(context),
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                color:
                                    themeProvider.isDarkMode
                                        ? Colors.white
                                        : Colors.grey.shade700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  : Center(
                    child: Text(
                      "No schedules added yet.",
                      style: GoogleFonts.poppins(
                        fontSize: 16,
                        color:
                            themeProvider.isDarkMode
                                ? Colors.white
                                : Colors.grey.shade700,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class MuteZoneScreen extends StatefulWidget {
  @override
  _MuteZoneScreenState createState() => _MuteZoneScreenState();
}

class _MuteZoneScreenState extends State<MuteZoneScreen> {
  List<Map<String, Object>> _muteZones = [];

  @override
  void initState() {
    super.initState();
    _loadMuteZones();
  }

  Future<void> _loadMuteZones() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final zones = prefs.getStringList('mute_zones') ?? [];
    setState(() {
      _muteZones =
          zones.map((zone) {
            final parts = zone.split(',');
            return <String, Object>{
              "name": parts[0],
              "latitude": double.parse(parts[1]),
              "longitude": double.parse(parts[2]),
              "radius": double.parse(parts[3]),
            };
          }).toList();
    });
  }

  Future<void> _saveMuteZones() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final zones =
        _muteZones.map((zone) {
          return "${zone["name"]},${zone["latitude"]},${zone["longitude"]},${zone["radius"]}";
        }).toList();
    await prefs.setStringList('mute_zones', zones);
  }

  void _addMuteZone(String name, double lat, double lon, double radius) {
    setState(() {
      _muteZones.add(<String, Object>{
        "name": name,
        "latitude": lat,
        "longitude": lon,
        "radius": radius,
      });
    });
    _saveMuteZones();
  }

  void _editMuteZone(
    int index,
    String name,
    double lat,
    double lon,
    double radius,
  ) {
    setState(() {
      _muteZones[index] = <String, Object>{
        "name": name,
        "latitude": lat,
        "longitude": lon,
        "radius": radius,
      };
    });
    _saveMuteZones();
  }

  void _deleteMuteZone(int index) {
    setState(() {
      _muteZones.removeAt(index);
    });
    _saveMuteZones();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Mute Zones"),
        actions: [
          IconButton(
            icon: Icon(Icons.add),
            onPressed: () => _showAddMuteZoneDialog(context),
          ),
        ],
      ),
      body:
          _muteZones.isEmpty
              ? Center(
                child: Text(
                  "No mute zones added yet.",
                  style: GoogleFonts.poppins(fontSize: 16),
                ),
              )
              : ListView.builder(
                itemCount: _muteZones.length,
                itemBuilder: (context, index) {
                  final zone = _muteZones[index];
                  return Card(
                    elevation: 4,
                    margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    child: ListTile(
                      title: Text(
                        zone["name"].toString(),
                        style: GoogleFonts.poppins(fontSize: 16),
                      ),
                      subtitle: Text(
                        "Lat: ${zone["latitude"]}, Lon: ${zone["longitude"]}, Radius: ${zone["radius"]} m",
                        style: GoogleFonts.poppins(fontSize: 14),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(Icons.edit, color: Colors.blue),
                            onPressed:
                                () => _showEditMuteZoneDialog(context, index),
                          ),
                          IconButton(
                            icon: Icon(Icons.delete, color: Colors.red),
                            onPressed: () => _deleteMuteZone(index),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
    );
  }

  void _showAddMuteZoneDialog(BuildContext context) {
    final _formKey = GlobalKey<FormState>();
    String _name = '';
    double _latitude = 0.0;
    double _longitude = 0.0;
    double _radius = 0.0;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Add Mute Zone"),
          content: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  decoration: InputDecoration(labelText: "Name"),
                  onSaved: (value) => _name = value!,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a name';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: "Latitude"),
                  keyboardType: TextInputType.number,
                  onSaved: (value) => _latitude = double.parse(value!),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a latitude';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: "Longitude"),
                  keyboardType: TextInputType.number,
                  onSaved: (value) => _longitude = double.parse(value!),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a longitude';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: "Radius (in m)"),
                  keyboardType: TextInputType.number,
                  onSaved: (value) => _radius = double.parse(value!),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a radius';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                if (_formKey.currentState!.validate()) {
                  _formKey.currentState!.save();
                  _addMuteZone(_name, _latitude, _longitude, _radius);
                  Navigator.pop(context);
                }
              },
              child: Text("Save"),
            ),
          ],
        );
      },
    );
  }

  void _showEditMuteZoneDialog(BuildContext context, int index) {
    final _formKey = GlobalKey<FormState>();
    final zone = _muteZones[index];
    String _name = zone["name"].toString();
    double _latitude = zone["latitude"] as double;
    double _longitude = zone["longitude"] as double;
    double _radius = zone["radius"] as double;

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text("Edit Mute Zone"),
          content: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  decoration: InputDecoration(labelText: "Name"),
                  initialValue: _name,
                  onSaved: (value) => _name = value!,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a name';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: "Latitude"),
                  keyboardType: TextInputType.number,
                  initialValue: _latitude.toString(),
                  onSaved: (value) => _latitude = double.parse(value!),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a latitude';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: "Longitude"),
                  keyboardType: TextInputType.number,
                  initialValue: _longitude.toString(),
                  onSaved: (value) => _longitude = double.parse(value!),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a longitude';
                    }
                    return null;
                  },
                ),
                TextFormField(
                  decoration: InputDecoration(labelText: "Radius"),
                  keyboardType: TextInputType.number,
                  initialValue: _radius.toString(),
                  onSaved: (value) => _radius = double.parse(value!),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a radius';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text("Cancel"),
            ),
            TextButton(
              onPressed: () {
                if (_formKey.currentState!.validate()) {
                  _formKey.currentState!.save();
                  _editMuteZone(index, _name, _latitude, _longitude, _radius);
                  Navigator.pop(context);
                }
              },
              child: Text("Save"),
            ),
          ],
        );
      },
    );
  }
}

class ScheduleScreen extends StatefulWidget {
  @override
  _ScheduleScreenState createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  @override
  void initState() {
    super.initState();
    _loadSchedule();
  }

  Future<void> _loadSchedule() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    final start = prefs.getString('start_time');
    final end = prefs.getString('end_time');
    if (start != null && end != null) {
      setState(() {
        _startTime = TimeOfDay(
          hour: int.parse(start.split(':')[0]),
          minute: int.parse(start.split(':')[1]),
        );
        _endTime = TimeOfDay(
          hour: int.parse(end.split(':')[0]),
          minute: int.parse(end.split(':')[1]),
        );
      });
    }
  }

  Future<void> _deleteSchedule() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('start_time');
    await prefs.remove('end_time');
    setState(() {
      _startTime = null;
      _endTime = null;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text("Schedule deleted successfully!")));
  }

  Future<void> _saveSchedule() async {
    if (_startTime != null && _endTime != null) {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'start_time',
        "${_startTime!.hour}:${_startTime!.minute}",
      );
      await prefs.setString(
        'end_time',
        "${_endTime!.hour}:${_endTime!.minute}",
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Schedule saved successfully!")));
    }
  }

  Future<void> _selectTime(BuildContext context, bool isStartTime) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime:
          isStartTime
              ? _startTime ?? TimeOfDay.now()
              : _endTime ?? TimeOfDay.now(),
    );
    if (picked != null) {
      setState(() {
        if (isStartTime) {
          _startTime = picked;
        } else {
          _endTime = picked;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("Schedules")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            ListTile(
              title: Text("Start Time"),
              subtitle: Text(
                _startTime?.format(context) ?? "Not set",
                style: GoogleFonts.poppins(fontSize: 16),
              ),
              onTap: () => _selectTime(context, true),
            ),
            ListTile(
              title: Text("End Time"),
              subtitle: Text(
                _endTime?.format(context) ?? "Not set",
                style: GoogleFonts.poppins(fontSize: 16),
              ),
              onTap: () => _selectTime(context, false),
            ),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: _saveSchedule,
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                "Save Schedule",
                style: GoogleFonts.poppins(fontSize: 16),
              ),
            ),
            SizedBox(height: 20),
            ElevatedButton(
              onPressed: _deleteSchedule,
              style: ElevatedButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                backgroundColor:
                    Colors.red, // Use 'primary' instead of 'backgroundColor'
              ),
              child: Text(
                "Delete Schedule",
                style: GoogleFonts.poppins(fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
