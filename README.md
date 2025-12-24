# GPS Stabilizer App

A Flutter application demonstrating GPS stabilization techniques for walking navigation. Built for travel/tour apps where stable heading and position are critical for a good user experience.

## Features

- **Kalman Filter** - Smooths GPS position to reduce jitter
- **Heading Stabilizer** - Smooths compass heading using velocity-based calculations
- **Map Matching** (Optional) - Snaps GPS coordinates to roads using Mapbox API
- **Toggle Controls** - Enable/disable each filter in real-time to see the difference
- **Live Comparison** - Shows raw GPS trail vs stabilized trail side-by-side
- **Turn-by-Turn Navigation** - Walking directions with voice guidance
- **Route Visualization** - Google Maps style polyline with direction arrows

## Prerequisites

- Flutter SDK 3.0+
- Android SDK / Xcode for iOS
- Google Cloud Platform account with billing enabled

## Setup

### 1. Clone the repository

```bash
git clone <your-repo-url>
cd gps_stabilizer_app
```

### 2. Configure API Keys

#### Flutter .env file

```bash
cp .env.example .env
```

Edit `.env` and add your Google Maps API key:

```
GOOGLE_MAPS_API_KEY=your_actual_api_key_here
MAPBOX_ACCESS_TOKEN=your_mapbox_token_here  # Optional, for map matching
```

#### Android local.properties

Add to `android/local.properties`:

```properties
GOOGLE_MAPS_API_KEY=your_actual_api_key_here
```

### 3. Enable Required Google APIs

Go to [Google Cloud Console](https://console.cloud.google.com/apis/library) and enable:

1. **Maps SDK for Android** - [Enable](https://console.cloud.google.com/apis/library/maps-android-backend.googleapis.com)
2. **Maps SDK for iOS** - [Enable](https://console.cloud.google.com/apis/library/maps-ios-backend.googleapis.com)
3. **Routes API** - [Enable](https://console.cloud.google.com/apis/library/routes.googleapis.com)
4. **Directions API** (optional fallback) - [Enable](https://console.cloud.google.com/apis/library/directions-backend.googleapis.com)

### 4. Install dependencies

```bash
flutter pub get
```

### 5. Run the app

```bash
# Android
flutter run -d <device_id>

# iOS
flutter run -d <device_id>
```

## Usage

1. **Start GPS Tracking** - Tap the green play button
2. **Set Destination** - Long press anywhere on the map
3. **Toggle Filters** - Use the left panel to enable/disable:
   - K (Kalman Filter)
   - H (Heading Stabilizer)
   - M (Map Matching)
   - R (Raw GPS marker)
   - S (Stabilized marker)
4. **Follow User** - Tap the location button to re-center

## Architecture

```
lib/
├── main.dart                 # App entry point
├── filters/
│   ├── kalman_filter.dart    # GPS position smoothing
│   ├── heading_stabilizer.dart # Compass heading smoothing
│   └── coordinate_utils.dart  # Haversine distance calculations
├── services/
│   ├── routing_service.dart   # Google Routes/Directions API
│   └── map_matching_service.dart # Mapbox map matching
├── state/
│   └── navigation_state.dart  # App state with Provider
├── screens/
│   └── navigation_screen.dart # Main map screen
└── widgets/
    ├── filter_panel.dart      # Filter toggle buttons
    ├── navigation_panel.dart  # Turn-by-turn instructions
    └── stats_panel.dart       # Distance/accuracy stats
```

## How It Works

### Kalman Filter
Uses exponential smoothing to reduce GPS jitter while still responding to real movement:
- Low smoothing factor (0.3) for gradual changes
- Higher trust (0.6) when significant movement detected (>5m)

### Heading Stabilizer
Combines compass heading with velocity-based heading:
- Uses velocity direction when moving (more stable)
- Falls back to compass when stationary
- Smooths transitions to prevent sudden jumps

### Map Matching
Optional feature using Mapbox Map Matching API:
- Batches GPS points for efficiency
- Snaps to nearest road
- Returns road name for display

## License

MIT License

## Contributing

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request
