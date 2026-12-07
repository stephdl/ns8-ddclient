<!--
  Copyright (C) 2026 Nethesis S.r.l.
  SPDX-License-Identifier: GPL-3.0-or-later
-->
<template>
  <NsModal
    size="default"
    :visible="isShown"
    :primaryButtonDisabled="loading.save"
    @modal-hidden="$emit('hide')"
    @primary-click="save"
  >
    <template slot="title">{{
      isEdit ? $t("hosts.edit_host") : $t("hosts.add_host")
    }}</template>
    <template slot="content">
      <cv-form @submit.prevent="save">
        <NsTextInput
          :label="$t('settings.ddclient_fqdn')"
          placeholder="ddclient.example.org"
          v-model.trim="form.host"
          class="mg-bottom"
          :invalid-message="$t(error.host)"
          :disabled="loading.save"
          ref="host"
        >
          <template #tooltip>{{
            $t("settings.ddclient_fqdn_tooltip")
          }}</template>
        </NsTextInput>
        <NsComboBox
          :key="protocolComboKey"
          v-model="form.protocol"
          :title="$t('settings.ddclient_protocol')"
          :label="$t('settings.ddclient_protocol_placeholder')"
          :helperText="$t('settings.ddclient_protocol_tooltip')"
          :options="protocolOptions"
          :autoFilter="true"
          :autoHighlight="true"
          :userInputLabel="core.$t('common.user_input_l')"
          :invalid-message="$t(error.protocol)"
          :disabled="loading.save"
          class="mg-bottom"
          ref="protocol"
        />
        <NsTextInput
          :label="$t('settings.provider_fqdn')"
          :placeholder="defaultServer || 'providers.example.org'"
          :helper-text="$t('settings.provider_fqdn_helper')"
          v-model.trim="form.server"
          class="mg-bottom"
          :invalid-message="$t(error.server)"
          :disabled="loading.save"
          ref="server"
        />
        <NsTextInput
          v-if="usesVar('login')"
          :label="$t('settings.ddclient_login')"
          placeholder="username"
          v-model.trim="form.login"
          class="mg-bottom"
          :invalid-message="$t(error.login)"
          :disabled="loading.save"
          ref="login"
        />
        <NsTextInput
          v-if="usesVar('password')"
          :label="$t('settings.ddclient_password')"
          :placeholder="secretPlaceholder('password')"
          type="password"
          v-model.trim="form.password"
          class="mg-bottom"
          :invalid-message="$t(error.password)"
          :disabled="loading.save"
          ref="password"
        />
        <NsTextInput
          v-if="usesVar('apikey')"
          :label="$t('settings.ddclient_apikey')"
          :placeholder="secretPlaceholder('apikey')"
          type="password"
          v-model.trim="form.apikey"
          class="mg-bottom"
          :invalid-message="$t(error.apikey)"
          :disabled="loading.save"
          ref="apikey"
        />
        <NsTextInput
          v-if="usesVar('secretapikey')"
          :label="$t('settings.ddclient_secretapikey')"
          :placeholder="secretPlaceholder('secretapikey')"
          type="password"
          v-model.trim="form.secretapikey"
          class="mg-bottom"
          :invalid-message="$t(error.secretapikey)"
          :disabled="loading.save"
          ref="secretapikey"
        />
        <NsTextInput
          v-if="usesVar('root-domain')"
          :label="$t('settings.ddclient_root_domain')"
          placeholder="example.com"
          :helper-text="$t('settings.ddclient_root_domain_helper')"
          v-model.trim="form.root_domain"
          class="mg-bottom"
          :invalid-message="$t(error.root_domain)"
          :disabled="loading.save"
          ref="root_domain"
        />
        <NsToggle
          value="ipv6"
          :label="$t('settings.enable_ipv6')"
          v-model="form.ipv6"
          :disabled="loading.save"
          class="mg-bottom"
        >
          <template slot="text-left">{{ $t("settings.disabled") }}</template>
          <template slot="text-right">{{ $t("settings.enabled") }}</template>
        </NsToggle>
        <NsInlineNotification
          v-if="error.save"
          kind="error"
          :title="isEdit ? $t('action.alter-host') : $t('action.add-host')"
          :description="error.save"
          :showCloseButton="false"
        />
      </cv-form>
    </template>
    <template slot="secondary-button">{{ core.$t("common.cancel") }}</template>
    <template slot="primary-button">{{ $t("settings.save") }}</template>
  </NsModal>
</template>

<script>
import to from "await-to-js";
import descriptor from "../../../imageroot/etc/protocols.json";
import { mapState } from "vuex";
import { UtilService, TaskService } from "@nethserver/ns8-ui-lib";

const emptyForm = () => ({
  host: "",
  protocol: "",
  server: "",
  login: "",
  password: "",
  apikey: "",
  secretapikey: "",
  root_domain: "",
  ipv6: false,
});

export default {
  name: "HostModal",
  mixins: [UtilService, TaskService],
  props: {
    isShown: Boolean,
    // null to add a host, the host entry of get-configuration to edit it
    host: { type: Object, default: null },
  },
  data() {
    return {
      protocols: descriptor.protocols,
      form: emptyForm(),
      protocolComboKey: 0,
      loading: { save: false },
      error: {
        save: "",
        host: "",
        protocol: "",
        server: "",
        login: "",
        password: "",
        apikey: "",
        secretapikey: "",
        root_domain: "",
      },
    };
  },
  computed: {
    ...mapState(["instanceName", "core"]),
    isEdit() {
      return !!this.host;
    },
    protocolOptions() {
      return Object.keys(this.protocols)
        .sort()
        .map((name) => ({ name, label: name, value: name }));
    },
    protocolVars() {
      const protocol = this.protocols[this.form.protocol];
      return protocol ? protocol.vars : [];
    },
    defaultServer() {
      const protocol = this.protocols[this.form.protocol];
      return protocol ? protocol.server : "";
    },
    // Secrets are stored for one protocol: after a switch they are cleared
    storedSecrets() {
      return this.host && this.form.protocol === this.host.protocol
        ? this.host.stored_secrets
        : [];
    },
  },
  watch: {
    isShown(shown) {
      if (shown) {
        this.clearErrors(this);
        this.error.save = "";
        this.form = this.host
          ? {
              ...emptyForm(),
              host: this.host.host,
              protocol: this.host.protocol,
              server: this.host.server,
              login: this.host.login,
              root_domain: this.host.root_domain,
              ipv6: this.host.ipv6,
            }
          : emptyForm();
        // The combo box keeps its own display value: recreate it to match the form
        this.protocolComboKey++;
        setTimeout(() => this.focusElement("host"), 300);
      }
    },
  },
  methods: {
    usesVar(varName) {
      return this.protocolVars.some((v) => v.name === varName);
    },
    secretPlaceholder(varName) {
      return this.storedSecrets.includes(varName)
        ? this.$t("settings.secret_placeholder_leave_empty_for_unchanged")
        : "";
    },
    validate() {
      this.clearErrors(this);
      let focusField = "";

      const fail = (field, message) => {
        this.error[field] = message;
        focusField = focusField || field;
      };

      if (!this.form.host) {
        fail("host", "common.required");
      }
      if (!this.protocols[this.form.protocol]) {
        fail("protocol", "settings.ddclient_protocol_required");
      }
      for (const v of this.protocolVars) {
        const isStored = v.secret && this.storedSecrets.includes(v.name);
        const field = v.name.replace(/-/g, "_");
        if (v.required && !this.form[field] && !isStored) {
          fail(field, "common.required");
        }
      }
      if (focusField) {
        this.focusElement(focusField);
      }
      return !focusField;
    },
    async save() {
      if (!this.validate()) {
        return;
      }
      this.loading.save = true;
      this.error.save = "";
      const taskAction = this.isEdit ? "alter-host" : "add-host";
      const eventId = this.getUuid();

      this.core.$root.$once(
        `${taskAction}-aborted-${eventId}`,
        this.saveAborted
      );
      this.core.$root.$once(
        `${taskAction}-validation-failed-${eventId}`,
        this.saveValidationFailed
      );
      this.core.$root.$once(
        `${taskAction}-completed-${eventId}`,
        this.saveCompleted
      );

      // Fields of other protocols are not sent, they would be written to the config
      const data = { ...this.form };
      for (const name of ["login", "password", "apikey", "secretapikey"]) {
        if (!this.usesVar(name)) {
          data[name] = "";
        }
      }
      if (!this.usesVar("root-domain")) {
        data.root_domain = "";
      }
      if (this.isEdit) {
        data.id = this.host.id;
      }

      const res = await to(
        this.createModuleTaskForApp(this.instanceName, {
          action: taskAction,
          data,
          extra: {
            title: this.$t("action." + taskAction),
            description: this.$t("settings.configuring"),
            eventId,
          },
        })
      );
      const err = res[0];

      if (err) {
        console.error(`error creating task ${taskAction}`, err);
        this.error.save = this.getErrorMessage(err);
        this.loading.save = false;
      }
    },
    saveAborted(taskResult, taskContext) {
      console.error(`${taskContext.action} aborted`, taskResult);
      this.error.save = this.$t("error.generic_error");
      this.loading.save = false;
    },
    saveValidationFailed(validationErrors) {
      this.loading.save = false;
      let focusAlreadySet = false;

      for (const validationError of validationErrors) {
        const param = validationError.parameter;
        const key = "settings." + validationError.error;
        const message = this.$te(key) ? key : "error.validation_error";
        // An error without a form field, like a host removed meanwhile
        if (!(param in this.error)) {
          this.error.save = this.$t(message);
          continue;
        }
        this.error[param] = message;

        if (!focusAlreadySet && this.$refs[param]) {
          this.focusElement(param);
          focusAlreadySet = true;
        }
      }
    },
    saveCompleted() {
      this.loading.save = false;
      this.$emit("saved");
    },
  },
};
</script>

<style scoped lang="scss">
@import "../styles/carbon-utils";

.mg-bottom {
  margin-bottom: $spacing-06;
}
</style>
