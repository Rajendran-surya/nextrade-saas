import { Injectable, ServiceUnavailableException, BadGatewayException } from '@nestjs/common';

const BASE_URL = 'https://api.e2enetworks.com/myaccount/api/v1';

@Injectable()
export class E2ENetworksClient {
  private config() {
    const apiKey = process.env.E2E_API_KEY?.trim();
    const authToken = process.env.E2E_API_TOKEN?.trim();
    const projectId = process.env.E2E_PROJECT_ID?.trim();
    const location = (process.env.E2E_REGION || 'Chennai').trim();
    if (!apiKey || !authToken || !projectId) {
      throw new ServiceUnavailableException('E2E provisioning is not configured. Set E2E_API_KEY, E2E_API_TOKEN and E2E_PROJECT_ID in the backend environment.');
    }
    if (!/^\d+$/.test(projectId)) throw new ServiceUnavailableException('E2E_PROJECT_ID must be a numeric project ID.');
    if (!['Chennai', 'Delhi'].includes(location)) throw new ServiceUnavailableException('E2E_REGION must be Chennai or Delhi.');
    return { apiKey, authToken, projectId, location };
  }

  private async request(path: string, method = 'GET', body?: unknown) {
    const config = this.config();
    const url = new URL(`${BASE_URL}${path}`);
    url.searchParams.set('project_id', config.projectId);
    url.searchParams.set('apikey', config.apiKey);
    url.searchParams.set('location', config.location);
    let response: Response;
    try {
      response = await fetch(url, {
        method,
        headers: {
          Authorization: `Bearer ${config.authToken}`,
          Accept: 'application/json',
          'Content-Type': 'application/json',
        },
        ...(body === undefined ? {} : { body: JSON.stringify(body) }),
        signal: AbortSignal.timeout(30000),
      });
    } catch (error: any) {
      throw new BadGatewayException({
        message: 'Unable to reach E2E Networks API',
        provider: 'E2E_NETWORKS',
        transportError: error?.message ?? 'Network error',
      });
    }
    const raw = await response.text();
    let payload: any;
    try { payload = raw ? JSON.parse(raw) : {}; } catch { payload = { message: raw }; }
    if (!response.ok || (payload?.code && Number(payload.code) >= 400) || payload?.errors && Object.keys(payload.errors).length) {
      throw new BadGatewayException({
        message: payload?.message || `E2E Networks returned HTTP ${response.status}`,
        provider: 'E2E_NETWORKS',
        httpStatus: response.status,
        providerErrors: payload?.errors ?? null,
      });
    }
    return payload;
  }

  async listUbuntuPlans() {
    const config = this.config();
    const url = new URL(`${BASE_URL}/images/`);
    url.searchParams.set('project_id', config.projectId);
    url.searchParams.set('apikey', config.apiKey);
    url.searchParams.set('location', config.location);
    url.searchParams.set('category', 'Ubuntu');
    url.searchParams.set('os', 'Ubuntu');
    url.searchParams.set('osversion', '24.04');
    let response: Response;
    try {
      response = await fetch(url, {
        headers: { Authorization: `Bearer ${config.authToken}`, Accept: 'application/json' },
        signal: AbortSignal.timeout(20000),
      });
    } catch (error: any) {
      throw new BadGatewayException({ message: 'Unable to load current E2E plans', transportError: error?.message });
    }
    const payload: any = await response.json().catch(() => ({}));
    if (!response.ok || Number(payload?.code ?? response.status) >= 400) {
      throw new BadGatewayException({ message: payload?.message || 'E2E plan catalogue request failed', providerErrors: payload?.errors ?? null });
    }
    const rows = Array.isArray(payload?.data) ? payload.data : [];
    return rows.map((row: any) => ({
      plan: row.plan,
      name: row.name,
      image: row.image,
      imageId: row.image_id ?? row.imageId ?? row.specs?.image_id ?? null,
      skuName: row.specs?.sku_name ?? row.name,
      cpu: Number(row.specs?.cpu ?? 0),
      ramGb: Number(row.specs?.ram ?? 0),
      diskGb: Number(row.specs?.disk_space ?? 0),
      monthlyPricePaise: Number(row.specs?.price_per_month ?? 0),
      currency: 'INR',
      region: config.location,
    })).filter((row: any) => row.plan && row.image && row.monthlyPricePaise > 0);
  }

  async reserveIpv4() {
    const payload = await this.request('/reserve_ips/', 'POST', {});
    const data = payload?.data;
    if (!data?.ip_address || !data?.reserve_id) {
      throw new BadGatewayException({ message: 'E2E did not return a reserved IPv4 address and reservation ID', providerResponse: payload });
    }
    return { ipAddress: String(data.ip_address), reserveId: Number(data.reserve_id), raw: payload };
  }

  async createNode(input: {
    name: string;
    plan: string;
    image: string;
    imageId?: number;
    reservedIp: string;
    sshPublicKey: string;
    startScripts?: string[];
  }) {
    const payload = await this.request('/nodes/', 'POST', {
      label: 'NexTrade broker gateway',
      name: input.name,
      plan: input.plan,
      image: input.image,
      ...(Number.isFinite(Number(input.imageId)) ? { image_id: Number(input.imageId) } : {}),
      is_saved_image: false,
      saved_image_template_id: null,
      ssh_keys: [input.sshPublicKey],
      start_scripts: input.startScripts ?? [],
      disable_password: true,
      backups: false,
      is_encryption_required: false,
      isEncryptionEnabled: false,
      enable_bitninja: false,
      default_public_ip: false,
      reserve_ip: input.reservedIp,
      is_ipv6_availed: false,
      is_private: false,
      number_of_instances: 1,
    });
    const data = payload?.data;
    const node = Array.isArray(data) ? data[0] : data?.node ?? data;
    const nodeId = node?.id ?? node?.vm_id ?? node?.node_id;
    if (!nodeId) throw new BadGatewayException({ message: 'E2E did not return a node ID. Provisioning cannot be marked successful.', providerResponse: payload });
    return { nodeId: String(nodeId), raw: payload };
  }

  async listNodes() {
    const payload = await this.request('/nodes/');
    return Array.isArray(payload?.data) ? payload.data : [];
  }

  async getReservedIps() {
    const payload = await this.request('/reserve_ips/');
    return Array.isArray(payload?.data) ? payload.data : [];
  }
}
