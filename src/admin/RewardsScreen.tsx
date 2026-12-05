import React, { useState, useEffect } from "react";
import {
  View,
  Text,
  ScrollView,
  StyleSheet,
  ActivityIndicator,
  KeyboardAvoidingView,
  Platform,
} from "react-native";
import { useNavigation } from "@react-navigation/native";
import AsyncStorage from "@react-native-async-storage/async-storage";
import { Gift } from "lucide-react-native";
import { API_BASE } from "../../config/api";
import Navbar from "./Navbar";
import { showToast } from "../utils/notifications";
import AdminBottomTabs from "./AdminBottomTabs";

export default function RewardsScreen() {
  const navigation = useNavigation<any>();

  const [points, setPoints] = useState(0);
  const [loading, setLoading] = useState(true);

  // ─── Fetch Balance ───
  useEffect(() => {
    const fetchBalance = async () => {
      try {
        setLoading(true);
        const token = await AsyncStorage.getItem("token");
        if (!token) {
          navigation.replace("Login");
          return;
        }

        const res = await fetch(`${API_BASE}/me`, {
          headers: { Authorization: `Bearer ${token}` },
        });

        if (!res.ok) throw new Error("Failed to load balance");

        const data = await res.json();
        if (data.success && data.user) {
          const rewardPoints =
            data.user.rewardPoints || data.user.totalRewards || 0;
          setPoints(Number(rewardPoints));
        }
      } catch (err) {
        console.warn(err);
        showToast("error", "Error", "Could not load balance");
      } finally {
        setLoading(false);
      }
    };

    fetchBalance();
  }, [navigation]);

  if (loading) {
    return (
      <View style={styles.center}>
        <ActivityIndicator size="large" color="#ff0000" />
        <Text style={styles.loadingText}>Loading balance...</Text>
      </View>
    );
  }

  return (
    <KeyboardAvoidingView
      style={styles.container}
      behavior={Platform.OS === "ios" ? "padding" : undefined}
      keyboardVerticalOffset={Platform.OS === "ios" ? 24 : 0}
    >
      <Navbar onMenuPress={() => {}} points={0} />

      <ScrollView
        showsVerticalScrollIndicator={false}
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={styles.scrollContent}
      >
        {/* Balance Card */}
        <View style={styles.balanceCard}>
          <View style={styles.balanceRow}>
            <View>
              <Text style={styles.balanceLabel}>VidBuxApp Points</Text>
              <Text style={styles.balanceValue}>
                {Number(points).toFixed(2)}
              </Text>
            </View>
            <Gift size={48} color="#facc15" style={{ opacity: 0.85 }} />
          </View>
          <Text style={styles.pointsText}>
            Promotional points for use within VidBuxApp only. Points cannot be
            exchanged for cash.
          </Text>
        </View>

        <View style={styles.noticeBox}>
          <Text style={styles.noticeText}>
            Points are in-app rewards only and cannot be redeemed for money.
          </Text>
        </View>
      </ScrollView>

      {/* Bottom Tabs */}
      <AdminBottomTabs navigation={navigation} />
    </KeyboardAvoidingView>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: "#0f0f0f",
  },
  center: {
    flex: 1,
    backgroundColor: "#0f0f0f",
    justifyContent: "center",
    alignItems: "center",
  },
  loadingText: {
    color: "#aaa",
    marginTop: 12,
  },
  scrollContent: {
    flexGrow: 1,
    padding: 16,
    paddingBottom: 160,
  },
  balanceCard: {
    backgroundColor: "#1a1a2e",
    borderRadius: 16,
    padding: 20,
    marginBottom: 24,
    borderWidth: 1,
    borderColor: "#333",
  },
  balanceRow: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    marginBottom: 10,
  },
  balanceLabel: {
    color: "#a1a1aa",
    fontSize: 14,
  },
  balanceValue: {
    color: "#fff",
    fontSize: 36,
    fontWeight: "700",
    marginTop: 4,
  },
  pointsText: {
    color: "#71717a",
    fontSize: 13,
  },
  noticeBox: {
    backgroundColor: "#422006",
    borderColor: "#92400e",
    borderWidth: 1,
    borderRadius: 12,
    padding: 14,
    marginBottom: 20,
  },
  noticeText: {
    color: "#fde68a",
    fontSize: 13,
    lineHeight: 19,
  },
});
