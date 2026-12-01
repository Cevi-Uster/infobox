<?php
/*
    "Chaeschtlizettel Plugin" Copyright (C) 2018 Matthias Kunz v/o Funke  (email : funke.uster@cevi.ch)
    "Chaeschtlizettel Plugin" is derived from "WordPress Plugin Template" Copyright (C) 2018 Michael Simpson  (email : michael.d.simpson@gmail.com)

    This file is part of WordPress Plugin Chaeschtlizettel for WordPress.

    Chaeschtlizettel is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    WordPress Plugin Template is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PUR/E.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with Contact Form to Database Extension.
    If not, see http://www.gnu.org/licenses/gpl-3.0.html
*/
require_once('Chaeschtlizettel_Plugin.php');

class Chaeschtlizettel_REST_Server extends WP_REST_Controller
{

  //The namespace and version for the REST SERVER
  var $my_namespace = 'chaeschtlizettel/v';
  var $my_version = '1';

  public function register_routes()
  {
    $namespace = $this->my_namespace . $this->my_version;
    $baseStufen = 'stufen';
    register_rest_route($namespace, '/' . $baseStufen, array(
      array(
        'methods' => WP_REST_Server::READABLE,
        'callback' => array($this, 'get_stufen'),
        'permission_callback' => array($this, 'get_stufen_permission')
      )
    ));

    register_rest_route($namespace, '/' . $baseStufen . "/update/", array(
      array(
        'methods' => WP_REST_Server::EDITABLE,
        'callback' => array($this, 'update_stufe'),
        'permission_callback' => array($this, 'update_stufe_permission')
      ),
      'schema' => array($this, 'get_update_stufen_schema')
    ));

    register_rest_route($namespace, '/' . $baseStufen . "/insert/", array(
      array(
        'methods' => WP_REST_Server::EDITABLE,
        'callback' => array($this, 'insert_stufe'),
        'permission_callback' => array($this, 'insert_stufe_permission')
      ),
      'schema' => array($this, 'get_insert_stufen_schema')
    ));

    register_rest_route($namespace, '/' . $baseStufen . "/delete/", array(
      array(
        'methods' => WP_REST_Server::EDITABLE,
        'callback' => array($this, 'delete_stufe'),
        'permission_callback' => array($this, 'delete_stufe_permission')
      ),
      'schema' => array($this, 'get_delete_stufen_schema')
    ));

    $baseStufenMember = 'stufenmember';
    register_rest_route($namespace, '/' . $baseStufenMember, array(
      array(
        'methods' => WP_REST_Server::READABLE,
        'callback' => array($this, 'get_stufenmember'),
        'permission_callback' => array($this, 'get_stufenmember_permission')
      )
    ));

    register_rest_route($namespace, '/' . $baseStufenMember . "/insert/", array(
      array(
        'methods' => WP_REST_Server::EDITABLE,
        'callback' => array($this, 'insert_stufenmember'),
        'permission_callback' => array($this, 'insert_stufenmember_permission')
      ),
      'schema' => array($this, 'get_insert_stufenmember_schema')
    ));

    register_rest_route($namespace, '/' . $baseStufenMember . "/update/", array(
      array(
        'methods' => WP_REST_Server::EDITABLE,
        'callback' => array($this, 'update_stufenmember'),
        'permission_callback' => array($this, 'update_stufenmember_permission')
      ),
      'schema' => array($this, 'get_update_stufenmember_schema')
    ));

    register_rest_route($namespace, '/' . $baseStufenMember . "/delete/", array(
      array(
        'methods' => WP_REST_Server::EDITABLE,
        'callback' => array($this, 'delete_stufenmember'),
        'permission_callback' => array($this, 'delete_stufenmember_permission')
      ),
      'schema' => array($this, 'get_delete_stufenmember_schema')
    ));

    register_rest_route(
      $namespace,
      '/chaeschtlizettel/(?P<id>\d+)',
      array(
        array(
          'methods' => WP_REST_Server::READABLE,
          'callback' => array($this, 'get_chaeschtlizettel'),
          'permission_callback' => array($this, 'get_chaeschtlizettel_permission'),
          'args' => array(
            'id' => array(
              'validate_callback' => function ($param, $request, $key) {
                return is_numeric($param);
              }
            )
          )
        )
      )
    );

  }

  // Register our REST Server
  public function hook_rest_server()
  {
    add_action('rest_api_init', array($this, 'register_routes'));
  }

  // ---------------------------------------------------------------------------
  // Helfer
  // ---------------------------------------------------------------------------

  private function table($name)
  {
    $plugin = new Chaeschtlizettel_Plugin();
    return $plugin->prefixTableName($name);
  }

  private function error($message, $status = 400)
  {
    return new WP_Error('chaeschtlizettel_' . ($status === 404 ? 'not_found' : ($status === 409 ? 'conflict' : ($status >= 500 ? 'server_error' : 'bad_request'))), $message, array('status' => $status));
  }

  /** JSON-Body als Array, sonst WP_Error 400. */
  private function json_body(WP_REST_Request $request)
  {
    $data = json_decode($request->get_body(), true);
    if (!is_array($data)) {
      return $this->error('Ungueltiger oder fehlender JSON-Body');
    }
    return $data;
  }

  /** Positive Ganzzahl aus $data[$key] oder WP_Error 400. */
  private function id_field($data, $key)
  {
    if (!isset($data[$key]) || !is_scalar($data[$key]) || !ctype_digit(strval($data[$key])) || intval($data[$key]) < 1) {
      return $this->error("Feld '$key' fehlt oder ist keine positive Ganzzahl");
    }
    return intval($data[$key]);
  }

  /**
   * Textfeld bereinigen. Fehlt das Feld: null (wenn nicht erforderlich) bzw. WP_Error.
   * Bereinigt Tags/Steuerzeichen (sanitize_text_field) und prueft die maximale Laenge.
   */
  private function text_field($data, $key, $maxLength, $required = false)
  {
    if (!array_key_exists($key, $data) || $data[$key] === null) {
      return $required ? $this->error("Feld '$key' fehlt") : null;
    }
    if (!is_scalar($data[$key])) {
      return $this->error("Feld '$key' muss ein Text sein");
    }
    $value = trim(sanitize_text_field(strval($data[$key])));
    if ($required && $value === '') {
      return $this->error("Feld '$key' darf nicht leer sein");
    }
    if (mb_strlen($value) > $maxLength) {
      return $this->error("Feld '$key' ist zu lang (max. $maxLength Zeichen)");
    }
    return $value;
  }

  private function stufe_exists($stufenId)
  {
    global $wpdb;
    $table = $this->table('stufen');
    return intval($wpdb->get_var($wpdb->prepare("SELECT COUNT(*) FROM $table WHERE stufen_id = %d", $stufenId))) > 0;
  }

  /**
   * Gemeinsame Felder (name, abteilung, jahrgang, email) pruefen und als [Daten, Formate] liefern.
   * Nur vorhandene Felder werden uebernommen (fehlende werden bei Updates nicht ueberschrieben).
   */
  private function stufe_fields($json)
  {
    $data = array();
    $formats = array();

    $name = $this->text_field($json, 'name', 100, true);
    if (is_wp_error($name)) return $name;
    $data['name'] = $name; $formats[] = '%s';

    $abteilung = $this->text_field($json, 'abteilung', 30);
    if (is_wp_error($abteilung)) return $abteilung;
    if ($abteilung !== null) { $data['abteilung'] = $abteilung; $formats[] = '%s'; }

    if (array_key_exists('jahrgang', $json)) {
      $jahrgang = $json['jahrgang'];
      if ($jahrgang === null || $jahrgang === '') {
        $data['jahrgang'] = null; $formats[] = '%d';
      } elseif (is_scalar($jahrgang) && ctype_digit(strval($jahrgang)) && strlen(strval($jahrgang)) <= 4) {
        $data['jahrgang'] = intval($jahrgang); $formats[] = '%d';
      } else {
        return $this->error("Feld 'jahrgang' muss eine Jahreszahl sein");
      }
    }

    $email = $this->text_field($json, 'email', 320);
    if (is_wp_error($email)) return $email;
    if ($email !== null) {
      if ($email !== '' && !is_email($email)) {
        return $this->error("Feld 'email' ist keine gueltige E-Mail-Adresse");
      }
      $data['email'] = $email; $formats[] = '%s';
    }

    return array($data, $formats);
  }

  // ---------------------------------------------------------------------------
  // Stufen
  // ---------------------------------------------------------------------------

  public function get_stufen_permission()
  {
    // Everyone may read this information (used by the app)!
    return true;
  }

  public function get_stufen(WP_REST_Request $request)
  {
    global $wpdb;
    $table_name = $this->table('stufen');
    $sql_stmt = "SELECT stufen_id, name, abteilung, jahrgang, email FROM $table_name ORDER BY abteilung, jahrgang DESC";
    return $wpdb->get_results($sql_stmt, OBJECT);
  }

  public function get_update_stufen_schema()
  {
    return json_decode(file_get_contents(__DIR__ . '/JSON_Schema_update_stufen.json'), true);
  }

  public function update_stufe_permission()
  {
    return current_user_can('manage_options');
  }

  public function update_stufe(WP_REST_Request $request)
  {
    global $wpdb;
    $json = $this->json_body($request);
    if (is_wp_error($json)) return $json;
    $stufenId = $this->id_field($json, 'stufen_id');
    if (is_wp_error($stufenId)) return $stufenId;
    $fields = $this->stufe_fields($json);
    if (is_wp_error($fields)) return $fields;
    list($data, $formats) = $fields;

    if (!$this->stufe_exists($stufenId)) {
      return $this->error('Stufe nicht gefunden', 404);
    }
    $duplicate = intval($wpdb->get_var($wpdb->prepare(
      "SELECT COUNT(*) FROM " . $this->table('stufen') . " WHERE name = %s AND stufen_id <> %d", $data['name'], $stufenId)));
    if ($duplicate > 0) {
      return $this->error('Eine Stufe mit diesem Namen existiert bereits', 409);
    }

    $result = $wpdb->update($this->table('stufen'), $data, array('stufen_id' => $stufenId), $formats, array('%d'));
    if ($result === false) {
      return $this->error('Stufe konnte nicht gespeichert werden', 500);
    }
    return $result;
  }

  public function get_insert_stufen_schema()
  {
    return json_decode(file_get_contents(__DIR__ . '/JSON_Schema_insert_stufen.json'), true);
  }

  public function insert_stufe_permission(WP_REST_Request $request)
  {
    return current_user_can('manage_options');
  }

  public function insert_stufe(WP_REST_Request $request)
  {
    global $wpdb;
    $json = $this->json_body($request);
    if (is_wp_error($json)) return $json;
    $fields = $this->stufe_fields($json);
    if (is_wp_error($fields)) return $fields;
    list($data, $formats) = $fields;

    $stufen_table_name = $this->table('stufen');
    $chaeschtlizettel_table_name = $this->table('chaeschtlizettel');

    $duplicate = intval($wpdb->get_var($wpdb->prepare("SELECT COUNT(*) FROM $stufen_table_name WHERE name = %s", $data['name'])));
    if ($duplicate > 0) {
      return $this->error('Eine Stufe mit diesem Namen existiert bereits', 409);
    }

    $data['erstellt'] = current_time('mysql');
    $formats[] = '%s';

    $wpdb->query('START TRANSACTION');
    $status = $wpdb->insert($stufen_table_name, $data, $formats);
    if ($status === false || !$wpdb->insert_id) {
      $wpdb->query('ROLLBACK');
      return $this->error('Stufe konnte nicht angelegt werden', 500);
    }
    $status = $wpdb->insert(
      $chaeschtlizettel_table_name,
      array('stufen_id' => intval($wpdb->insert_id), 'wo' => 'undefined'),
      array('%d', '%s')
    );
    if ($status === false) {
      $wpdb->query('ROLLBACK');
      return $this->error('Chaeschtlizettel der Stufe konnte nicht angelegt werden', 500);
    }
    $wpdb->query('COMMIT');
    return $status;
  }

  public function get_delete_stufen_schema()
  {
    return json_decode(file_get_contents(__DIR__ . '/JSON_Schema_delete_stufen.json'), true);
  }

  public function delete_stufe_permission()
  {
    return current_user_can('manage_options');
  }

  public function delete_stufe(WP_REST_Request $request)
  {
    global $wpdb;
    $json = $this->json_body($request);
    if (is_wp_error($json)) return $json;
    $stufenId = $this->id_field($json, 'stufen_id');
    if (is_wp_error($stufenId)) return $stufenId;

    $wpdb->query('START TRANSACTION');
    $deleted = $wpdb->delete($this->table('stufen'), array('stufen_id' => $stufenId), array('%d'));
    if ($deleted === false) {
      $wpdb->query('ROLLBACK');
      return $this->error('Stufe konnte nicht geloescht werden', 500);
    }
    if ($deleted === 0) {
      $wpdb->query('ROLLBACK');
      return $this->error('Stufe nicht gefunden', 404);
    }
    $result = $wpdb->delete($this->table('chaeschtlizettel'), array('stufen_id' => $stufenId), array('%d'));
    $members = $wpdb->delete($this->table('match_user_stufen'), array('stufen_id' => $stufenId), array('%d'));
    if ($result === false || $members === false) {
      $wpdb->query('ROLLBACK');
      return $this->error('Stufe konnte nicht vollstaendig geloescht werden', 500);
    }
    $wpdb->query('COMMIT');
    return $result;
  }

  // ---------------------------------------------------------------------------
  // Stufenmitglieder (Zuordnung WordPress-Benutzer <-> Stufe)
  // ---------------------------------------------------------------------------

  public function get_stufenmember_permission()
  {
    // Enthaelt Benutzernamen: nur fuer Administratoren. Die App benutzt diese Route nicht.
    return current_user_can('manage_options');
  }

  public function get_stufenmember(WP_REST_Request $request)
  {
    global $wpdb;
    $match_table = $this->table('match_user_stufen');
    $stufen_table = $this->table('stufen');
    $rows = $wpdb->get_results(
      "SELECT m.id, m.user_id, s.name AS stufen_name FROM $match_table m LEFT JOIN $stufen_table s ON s.stufen_id = m.stufen_id",
      OBJECT);

    $result = array();
    foreach ($rows as $row) {
      $user = get_user_by('id', $row->user_id);
      $result[] = array(
        "id" => $row->id,
        "user_name" => $user ? $user->user_login : "<unknown>",
        "stufen_name" => $row->stufen_name !== null ? $row->stufen_name : "<unknown>"
      );
    }
    usort($result, function ($a, $b) {
      return array($a['stufen_name'], $a['user_name']) <=> array($b['stufen_name'], $b['user_name']);
    });
    return $result;
  }

  public function get_insert_stufenmember_schema()
  {
    return json_decode(file_get_contents(__DIR__ . '/JSON_Schema_insert_stufenmember.json'), true);
  }

  public function insert_stufenmember_permission()
  {
    return current_user_can('manage_options');
  }

  /** Stufen-ID zu einem Stufennamen oder null. */
  private function stufen_id_by_name($name)
  {
    global $wpdb;
    $id = $wpdb->get_var($wpdb->prepare("SELECT stufen_id FROM " . $this->table('stufen') . " WHERE name = %s ORDER BY stufen_id LIMIT 1", $name));
    return $id === null ? null : intval($id);
  }

  public function insert_stufenmember(WP_REST_Request $request)
  {
    global $wpdb;
    $json = $this->json_body($request);
    if (is_wp_error($json)) return $json;
    $userId = $this->id_field($json, 'user_id');
    if (is_wp_error($userId)) return $userId;
    $stufenName = $this->text_field($json, 'stufen_name', 100, true);
    if (is_wp_error($stufenName)) return $stufenName;

    if (!get_user_by('id', $userId)) {
      return $this->error('Benutzer nicht gefunden');
    }
    $stufenId = $this->stufen_id_by_name($stufenName);
    if ($stufenId === null) {
      return $this->error('Stufe nicht gefunden');
    }
    $match_table = $this->table('match_user_stufen');
    $exists = intval($wpdb->get_var($wpdb->prepare("SELECT COUNT(*) FROM $match_table WHERE user_id = %d AND stufen_id = %d", $userId, $stufenId)));
    if ($exists > 0) {
      return $this->error('Die Person ist dieser Stufe bereits zugeordnet', 409);
    }

    $result = $wpdb->insert($match_table, array('user_id' => $userId, 'stufen_id' => $stufenId), array('%d', '%d'));
    if ($result === false) {
      return $this->error('Zuordnung konnte nicht gespeichert werden', 500);
    }
    return $result;
  }

  public function get_update_stufenmember_schema()
  {
    return json_decode(file_get_contents(__DIR__ . '/JSON_Schema_update_stufenmember.json'), true);
  }

  public function update_stufenmember_permission()
  {
    return current_user_can('manage_options');
  }

  public function update_stufenmember(WP_REST_Request $request)
  {
    global $wpdb;
    $json = $this->json_body($request);
    if (is_wp_error($json)) return $json;
    $id = $this->id_field($json, 'id');
    if (is_wp_error($id)) return $id;
    $userName = $this->text_field($json, 'user_name', 60, true);
    if (is_wp_error($userName)) return $userName;
    $stufenName = $this->text_field($json, 'stufen_name', 100, true);
    if (is_wp_error($stufenName)) return $stufenName;

    $user = get_user_by('login', $userName) ?: get_user_by('slug', $userName);
    if (!$user && ctype_digit($userName)) {
      $user = get_user_by('id', intval($userName));
    }
    if (!$user) {
      return $this->error('Benutzer nicht gefunden');
    }
    $stufenId = $this->stufen_id_by_name($stufenName);
    if ($stufenId === null) {
      return $this->error('Stufe nicht gefunden');
    }
    $match_table = $this->table('match_user_stufen');
    if (intval($wpdb->get_var($wpdb->prepare("SELECT COUNT(*) FROM $match_table WHERE id = %d", $id))) === 0) {
      return $this->error('Zuordnung nicht gefunden', 404);
    }

    $result = $wpdb->update($match_table, array('user_id' => intval($user->ID), 'stufen_id' => $stufenId), array('id' => $id), array('%d', '%d'), array('%d'));
    if ($result === false) {
      return $this->error('Zuordnung konnte nicht gespeichert werden', 500);
    }
    return $result;
  }

  public function get_delete_stufenmember_schema()
  {
    return json_decode(file_get_contents(__DIR__ . '/JSON_Schema_delete_stufenmember.json'), true);
  }

  public function delete_stufenmember_permission()
  {
    return current_user_can('manage_options');
  }

  public function delete_stufenmember(WP_REST_Request $request)
  {
    global $wpdb;
    $json = $this->json_body($request);
    if (is_wp_error($json)) return $json;
    $id = $this->id_field($json, 'id');
    if (is_wp_error($id)) return $id;

    $result = $wpdb->delete($this->table('match_user_stufen'), array('id' => $id), array('%d'));
    if ($result === false) {
      return $this->error('Zuordnung konnte nicht geloescht werden', 500);
    }
    if ($result === 0) {
      return $this->error('Zuordnung nicht gefunden', 404);
    }
    return $result;
  }

  // ---------------------------------------------------------------------------
  // Chaeschtlizettel (oeffentlich lesbar, von der App benutzt)
  // ---------------------------------------------------------------------------

  public function get_chaeschtlizettel_permission()
  {
    // Everyone may read this information!
    return true;
  }

  public function get_chaeschtlizettel(WP_REST_Request $request)
  {
    global $wpdb;
    $stufen_id = $request->get_param('id');
    $chaeschtli_table_name = $this->table('chaeschtlizettel');
    $stufen_table_name = $this->table('stufen');
    $sql_stmt = "SELECT c.*, s.email FROM $chaeschtli_table_name c INNER JOIN $stufen_table_name s ON c.stufen_id = s.stufen_id WHERE c.stufen_id = %d";
    $sql = $wpdb->prepare($sql_stmt, $stufen_id);
    $timezone = wp_timezone();
    $result = $wpdb->get_results($sql);
    if (empty($result)) {
      return new WP_Error('chaeschtlizettel_not_found', 'Chaeschtlizettel not found', array('status' => 404));
    }
    $chaeschtli = array(
      'stufen_id' => $result[0]->stufen_id,
      'geaendert' => (new DateTime($result[0]->geaendert, $timezone))->format(DateTime::ATOM),
      'wo' => $result[0]->wo,
      'von' => (new DateTime($result[0]->von, $timezone))->format(DateTime::ATOM),
      'bis' => (new DateTime($result[0]->bis, $timezone))->format(DateTime::ATOM),
      'mitnehmen' => $result[0]->mitnehmen,
      'infos' => $result[0]->infos,
      'email' => $result[0]->email,
    );

    return $chaeschtli;
  }
}
