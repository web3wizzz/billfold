export type NetworkId = "base-sepolia" | "ethereum-sepolia" | "polygon-amoy";

export type RemoteBalances = Record<NetworkId, number>;

export type NetworkOption = {
  id: NetworkId;
  name: string;
  eta: string;
  fee: number;
  /** lucide-react icon name for the picker. This module stays free of UI components. */
  icon: "layers" | "hexagon" | "pentagon";
};

export const NETWORKS: NetworkOption[] = [
  { id: "base-sepolia", name: "Base", eta: "About 20 seconds", fee: 0.05, icon: "layers" },
  { id: "ethereum-sepolia", name: "Ethereum", eta: "About 1 minute", fee: 0.15, icon: "hexagon" },
  { id: "polygon-amoy", name: "Polygon", eta: "About 15 seconds", fee: 0.02, icon: "pentagon" },
];

export function seedRemote(): RemoteBalances {
  return {
    "base-sepolia": 40,
    "ethereum-sepolia": 12,
    "polygon-amoy": 8,
  };
}

export function networkById(id: NetworkId): NetworkOption {
  const found = NETWORKS.find((item) => item.id === id);
  if (!found) throw new Error("Unknown network");
  return found;
}

export function roundUsdc(amount: number): number {
  return Math.round(amount * 100) / 100;
}

export function totalUsdc(arc: number, remote: RemoteBalances, unified: number): number {
  const elsewhere = NETWORKS.reduce((sum, item) => sum + (remote[item.id] ?? 0), 0);
  return roundUsdc(arc + elsewhere + unified);
}
