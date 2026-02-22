# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
npm start          # Start Expo dev server (prompts for platform)
npm run ios        # Launch iOS simulator
npm run android    # Launch Android emulator
npm run web        # Launch in web browser
npm run lint       # Run ESLint
```

There is no test suite configured in this project.

## Architecture

**scala-quaranta** is a cross-platform mobile/web app built with Expo 54, React Native 0.81, and TypeScript 5.9.

### Routing

Uses Expo Router v6 (file-based routing). The `app/` directory is the router root:
- `app/_layout.tsx` — root layout; wraps app with `ThemeProvider` and configures the `Stack` navigator
- `app/(tabs)/` — tab group; parenthesized folders are route groups (no URL segment)
- `app/(tabs)/_layout.tsx` — bottom tab bar configuration

Typed routes are enabled (`typedRoutes: true` in `app.json`), so route names are type-checked.

### Theming

Central color/font definitions live in `constants/theme.ts`. The `useThemeColor()` hook resolves colors for the active scheme. `ThemedText` and `ThemedView` in `components/` wrap their RN counterparts with automatic light/dark color selection.

### Cross-platform strategy

Platform-specific file variants use `.ios.tsx` or `.web.ts` suffixes — Expo's bundler picks the right file automatically. Examples:
- `components/ui/icon-symbol.ios.tsx` — SF Symbols (iOS native)
- `components/ui/icon-symbol.tsx` — Material Icons fallback (Android/web)
- `hooks/use-color-scheme.web.ts` — handles SSR hydration quirk on web

### Animations

`react-native-reanimated` (v4) and `react-native-gesture-handler` handle animations and gestures. The React Compiler is enabled (`reactCompiler: true` in `app.json`), so avoid manually memoizing with `useMemo`/`useCallback` unless profiling shows a need.

### Path aliases

`@/*` maps to the repo root (configured in `tsconfig.json`), so use `@/components/...`, `@/constants/...`, etc. for absolute imports.
